#include "SpotsMap.h"

#include <algorithm>
#include <cmath>

#include <QComboBox>
#include <QHBoxLayout>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMouseEvent>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPainter>
#include <QPolygonF>
#include <QToolTip>
#include <QUrl>
#include <QUrlQuery>
#include <QVBoxLayout>
#include <QXmlStreamReader>

#include "MultiSettings.hpp"
#include "Network/MqttClient.h"
#include "SpotsMapGeoData.h"

namespace
{
  double const pi = 3.14159265358979323846;
  double const rad = pi / 180.;
  double const earth_km = 6371.;
  double const km_per_mile = 1.609344;
  int const hour = 3600;
  int const cold = -25, hot = 10; // dB, the ends of the colour scale

  QColor snr_colour (int snr)
  {
    auto const t = qBound (0., double (snr - cold) / (hot - cold), 1.);
    return QColor::fromHsv (int (240. * (1. - t)), 255, 255);
  }

  void path_to (double lat1, double lon1, double lat2, double lon2, double * km, double * azimuth)
  {
    auto const p1 = lat1 * rad, p2 = lat2 * rad, dl = (lon2 - lon1) * rad;
    *km = earth_km * std::acos (qBound (-1., std::sin (p1) * std::sin (p2)
                                        + std::cos (p1) * std::cos (p2) * std::cos (dl), 1.));
    *azimuth = std::atan2 (std::sin (dl) * std::cos (p2),
                           std::cos (p1) * std::sin (p2) - std::sin (p1) * std::cos (p2) * std::cos (dl));
  }

  double round_up (double value)
  {
    auto const magnitude = std::pow (10., std::floor (std::log10 (value)));
    for (double step : {1., 1.5, 2., 2.5, 3., 4., 5., 6., 8.})
      if (value <= magnitude * step) return magnitude * step;
    return magnitude * 10.;
  }

  // as Bands::find() names them
  QString band_of (double hz)
  {
    static struct {double low, high; char const * name;} const bands[] =
      {
        {.1357, .1378, "2200m"}, {.472, .479, "630m"}, {1.8, 2., "160m"}, {3.5, 4., "80m"},
        {5.06, 5.45, "60m"}, {7., 7.3, "40m"}, {10., 10.15, "30m"}, {14., 14.35, "20m"},
        {18.068, 18.168, "17m"}, {21., 21.45, "15m"}, {24.89, 24.99, "12m"}, {28., 29.7, "10m"},
        {50., 54., "6m"}, {70., 71., "4m"}, {144., 148., "2m"}, {222., 225., "1.25m"},
        {420., 450., "70cm"}, {902., 928., "33cm"}, {1240., 1300., "23cm"},
      };
    for (auto const& band : bands)
      if (hz >= band.low * 1e6 && hz <= band.high * 1e6) return band.name;
    return QString {};
  }
}

SpotsMap::SpotsMap (MultiSettings * settings, QWidget * parent)
  : QWidget {parent}
  , settings_ {settings}
  , feed_ {new MqttClient {this}}
  , network_ {new QNetworkAccessManager {this}}
  , period_ {new QComboBox {this}}
  , bands_ {new QComboBox {this}}
  , lat_ {0.}
  , lon_ {0.}
  , located_ {false}
  , miles_ {false}
  , started_ {false}
  , history_fetched_ {0}
{
  setWindowTitle (tr ("Spots Map - who hears me"));
  setMinimumSize (360, 400);
  resize (620, 700);
  setMouseTracking (true);

  for (int minutes : {15, 30, 60})
    period_->addItem (tr ("Last %1 minutes").arg (minutes), minutes * 60);
  bands_->addItems ({tr ("This band"), tr ("All bands")});

  auto * row = new QHBoxLayout;
  row->addWidget (period_);
  row->addWidget (bands_);
  row->addStretch ();
  auto * layout = new QVBoxLayout {this};
  layout->addLayout (row);
  layout->addStretch ();

  // the same for every configuration
  restoreGeometry (settings_->common_value ("SpotsMapGeometry").toByteArray ());
  period_->setCurrentIndex (qBound (0, settings_->common_value ("SpotsMapPeriod", 0).toInt (), 2));
  bands_->setCurrentIndex (settings_->common_value ("SpotsMapAllBands", false).toBool () ? 1 : 0);

  connect (period_, static_cast<void (QComboBox::*) (int)> (&QComboBox::currentIndexChanged)
           , this, [this] {update ();});
  connect (bands_, static_cast<void (QComboBox::*) (int)> (&QComboBox::currentIndexChanged)
           , this, [this] {update ();});

  auto const server = qEnvironmentVariable ("WSJTZ_SPOTS_SERVER", "mqtt.pskreporter.info:1883").split (':');
  feed_->setServer (server.value (0), quint16 (server.value (1, "1883").toUInt ()));
  connect (feed_, &MqttClient::messageReceived, this, &SpotsMap::message);
  connect (feed_, &MqttClient::stateChanged, this, [this] (QString const& state) {
      state_ = feed_->isUp () ? tr ("live") : state;
      update ();
    });

  refresh_.setInterval (10 * 1000); // spots age
  connect (&refresh_, &QTimer::timeout, this, [this] {
      auto const oldest = QDateTime::currentSecsSinceEpoch () - hour;
      for (auto it = spots_.begin (); it != spots_.end ();)
        if (it->when < oldest) it = spots_.erase (it); else ++it;
      update ();
    });
  refresh_.start ();
}

void SpotsMap::save_settings ()
{
  settings_->set_common_value ("SpotsMapGeometry", saveGeometry ());
  settings_->set_common_value ("SpotsMapPeriod", period_->currentIndex ());
  settings_->set_common_value ("SpotsMapAllBands", bands_->currentIndex () == 1);
  settings_->set_common_value ("SpotsMapVisible", isVisible ());
}

bool SpotsMap::grid_to_lat_lon (QString const& grid, double * lat, double * lon)
{
  auto const g = grid.trimmed ().toUpper ().toLatin1 ();
  if (g.size () < 4 || g[0] < 'A' || g[0] > 'R' || g[1] < 'A' || g[1] > 'R'
      || g[2] < '0' || g[2] > '9' || g[3] < '0' || g[3] > '9') return false;
  *lon = (g[0] - 'A') * 20. - 180. + (g[2] - '0') * 2.;
  *lat = (g[1] - 'A') * 10. - 90. + (g[3] - '0');
  if (g.size () >= 6 && g[4] >= 'A' && g[4] <= 'X' && g[5] >= 'A' && g[5] <= 'X')
    {
      *lon += (g[4] - 'A' + .5) / 12.;
      *lat += (g[5] - 'A' + .5) / 24.;
    }
  else
    {
      *lon += 1.;
      *lat += .5;
    }
  return true;
}

void SpotsMap::set_station (QString const& call, QString const& grid)
{
  auto const new_call = call.trimmed ().toUpper ();
  auto const new_grid = grid.trimmed ().toUpper ();
  if (new_call == call_ && new_grid == grid_) return;
  bool const other_call = new_call != call_;
  call_ = new_call;
  grid_ = new_grid;
  located_ = grid_to_lat_lon (grid_, &lat_, &lon_);
  if (other_call)
    {
      spots_.clear ();
      history_fetched_ = 0;
      if (started_) subscribe ();
    }
  for (auto it = spots_.begin (); it != spots_.end (); ++it) locate (&*it);
  update ();
}

void SpotsMap::set_band (QString const& band)
{
  if (band == band_) return;
  band_ = band;
  update ();
}

void SpotsMap::set_miles (bool miles)
{
  miles_ = miles;
  update ();
}

void SpotsMap::showEvent (QShowEvent * event)
{
  QWidget::showEvent (event);
  if (!started_)
    {
      started_ = true;
      subscribe ();
    }
}

void SpotsMap::subscribe ()
{
  if (call_.isEmpty ())
    {
      feed_->stop ();
      state_ = tr ("no callsign set");
      return;
    }
  // a topic level can not hold a '/', the feed has '.' in its place
  auto topic_call = call_;
  topic_call.replace ('/', '.');
  feed_->setTopics ({QStringLiteral ("pskr/filter/v2/+/+/%1/#").arg (topic_call)});
  feed_->start ();
  fetch_history ();
}

void SpotsMap::fetch_history ()
{
  // PSK Reporter asks for no more than one query in five minutes
  auto const now = QDateTime::currentSecsSinceEpoch ();
  if (now - history_fetched_ < 300) return;
  history_fetched_ = now;
  QUrl url {qEnvironmentVariable ("WSJTZ_SPOTS_QUERY", "https://retrieve.pskreporter.info/query")};
  QUrlQuery query;
  query.addQueryItem ("flowStartSeconds", QString::number (-hour));
  query.addQueryItem ("senderCallsign", call_);
  query.addQueryItem ("rronly", "1");
  query.addQueryItem ("appcontact", "https://github.com/cwpowell/wsjt-z");
  url.setQuery (query);
  auto const asked_for = call_;
  auto * reply = network_->get (QNetworkRequest {url});
  connect (reply, &QNetworkReply::finished, this, [this, reply, asked_for] {
      reply->deleteLater ();
      // the live feed still works without this
      if (reply->error () != QNetworkReply::NoError || asked_for != call_) return;
      QXmlStreamReader reader {reply};
      while (!reader.atEnd () && !reader.hasError ())
        {
          if (reader.readNext () != QXmlStreamReader::StartElement
              || reader.name () != QLatin1String {"receptionReport"}) continue;
          auto const a = reader.attributes ();
          Spot spot;
          spot.call = a.value ("receiverCallsign").toString ().toUpper ();
          spot.grid = a.value ("receiverLocator").toString ();
          spot.band = band_of (a.value ("frequency").toDouble ());
          spot.mode = a.value ("mode").toString ();
          spot.snr = a.hasAttribute ("sNR") ? a.value ("sNR").toInt () : -99;
          spot.when = a.value ("flowStartSeconds").toLongLong ();
          add (spot);
        }
      update ();
    });
}

void SpotsMap::message (QString const& topic, QByteArray const& payload)
{
  auto const o = QJsonDocument::fromJson (payload).object ();
  if (o.value ("sc").toString ().toUpper () != call_) return;
  Spot spot;
  spot.call = o.value ("rc").toString ().toUpper ();
  spot.grid = o.value ("rl").toString ();
  spot.band = band_of (o.value ("f").toDouble ());
  if (spot.band.isEmpty ()) spot.band = o.value ("b").toString (topic.section ('/', 3, 3));
  spot.mode = o.value ("md").toString ();
  spot.snr = o.value ("rp").toInt (-99);
  spot.when = qint64 (o.value ("t").toDouble (0.));
  if (!spot.when) spot.when = QDateTime::currentSecsSinceEpoch ();
  add (spot);
  update ();
}

void SpotsMap::add (Spot spot)
{
  if (spot.call.isEmpty () || spot.call == call_
      || spot.when < QDateTime::currentSecsSinceEpoch () - hour) return;
  auto const key = spot.call + ' ' + spot.band;
  auto const old = spots_.constFind (key);
  if (old != spots_.constEnd () && old->when > spot.when) return;
  locate (&spot);
  spots_.insert (key, spot);
}

void SpotsMap::locate (Spot * spot) const
{
  double lat, lon;
  spot->km = -1.;
  spot->azimuth = 0.;
  if (located_ && grid_to_lat_lon (spot->grid, &lat, &lon))
    path_to (lat_, lon_, lat, lon, &spot->km, &spot->azimuth);
}

auto SpotsMap::shown () const -> QVector<Spot>
{
  QVector<Spot> result;
  auto const oldest = QDateTime::currentSecsSinceEpoch () - period_->currentData ().toInt ();
  for (auto const& spot : spots_)
    if (spot.when >= oldest && (bands_->currentIndex () == 1 || spot.band == band_)) result << spot;
  // the best reports are drawn last, on top
  std::sort (result.begin (), result.end (), [] (Spot const& a, Spot const& b) {return a.snr < b.snr;});
  return result;
}

void SpotsMap::paintEvent (QPaintEvent *)
{
  QPainter p {this};
  p.setRenderHint (QPainter::Antialiasing);
  p.fillRect (rect (), QColor {16, 16, 24});
  QColor const text {220, 220, 230}, dim {130, 130, 150};
  QFontMetrics const metrics {font ()};
  int const line = metrics.height ();

  auto const spots = shown ();
  dots_.clear ();

  int const top = period_->geometry ().bottom () + 6;
  p.setPen (text);
  p.drawText (QRect {0, top, width (), line}, Qt::AlignCenter
              , tr ("%1 @ %2 - %3 - heard by %4 - %5")
              .arg (call_, grid_, bands_->currentIndex () == 1 ? tr ("all bands") : band_)
              .arg (spots.size ()).arg (state_));
  Spot farthest;
  farthest.km = -1.;
  for (auto const& spot : spots) if (spot.km > farthest.km) farthest = spot;
  auto const distance = [this] (double km) {
    return miles_ ? tr ("%1 mi").arg (qRound (km / km_per_mile)) : tr ("%1 km").arg (qRound (km));
  };
  if (farthest.km >= 0.)
    {
      p.setPen (dim);
      p.drawText (QRect {0, top + line, width (), line}, Qt::AlignCenter
                  , tr ("Farthest: %1, %2").arg (farthest.call, distance (farthest.km)));
    }

  // colour scale
  int const bar_y = height () - 2 * line - 14;
  QRect const bar {width () / 5, bar_y, width () * 3 / 5, 12};
  for (int x = 0; x < bar.width (); ++x)
    p.fillRect (bar.left () + x, bar.top (), 1, bar.height ()
                , snr_colour (cold + (hot - cold) * x / qMax (1, bar.width () - 1)));
  p.setPen (dim);
  QRect const labels {bar.left (), bar.bottom () + 3, bar.width (), line};
  p.drawText (labels, Qt::AlignLeft, tr ("%1 dB").arg (cold));
  p.drawText (labels, Qt::AlignHCenter, tr ("SNR"));
  p.drawText (labels, Qt::AlignRight, tr ("+%1 dB").arg (hot));

  if (!located_)
    {
      p.setPen (text);
      p.drawText (rect (), Qt::AlignCenter, tr ("Set your grid in Settings, General"));
      return;
    }

  // the map, just large enough for the farthest spot
  int const map_top = top + 3 * line + 2;
  double const radius = qMin (width () / 2. - line - 14., (bar_y - line - 8 - map_top) / 2.);
  if (radius < 20.) return;
  QPointF const centre {width () / 2., map_top + radius};
  double const unit = miles_ ? km_per_mile : 1.;
  double const scale_km = qMin (pi * earth_km, round_up (qMax (farthest.km * 1.05, 2500.) / unit) * unit);

  auto const place = [=] (double km, double azimuth) {
    auto const r = radius * km / scale_km;
    return QPointF {centre.x () + std::sin (azimuth) * r, centre.y () - std::cos (azimuth) * r};
  };
  p.setPen (QPen {QColor {74, 116, 88}, 1.});
  // near the far side of the Earth an outline is stretched all round the rim
  auto const cut_km = qMin (scale_km, .97 * pi * earth_km);
  for (int i = 0; i < kGeoPolylineCount; ++i)
    {
      QPolygonF run;
      for (int j = kGeoPolylineStart[i]; j < kGeoPolylineStart[i + 1]; ++j)
        {
          double km, azimuth;
          path_to (lat_, lon_, kGeoPoints[j][0] / 100., kGeoPoints[j][1] / 100., &km, &azimuth);
          if (km <= cut_km)
            {
              run << place (km, azimuth);
              continue;
            }
          if (run.size () > 1) p.drawPolyline (run);
          run.clear ();
        }
      if (run.size () > 1) p.drawPolyline (run);
    }

  p.setBrush (Qt::NoBrush);
  p.setPen (QPen {QColor {90, 90, 110}, 1.});
  p.drawEllipse (centre, radius, radius);
  p.setPen (QPen {QColor {55, 55, 72}, 1., Qt::DotLine});
  p.drawEllipse (centre, radius / 2., radius / 2.);
  p.setPen (dim);
  p.drawText (QPointF {centre.x () + 6., centre.y () - radius + line}, distance (scale_km));
  p.drawText (QPointF {centre.x () + 6., centre.y () - radius / 2. + line}, distance (scale_km / 2.));
  p.setPen (text);
  double const edge = radius + line * .75;
  QPointF const compass[] = {{0., -edge}, {edge, 0.}, {0., edge}, {-edge, 0.}};
  QString const names[] = {tr ("N"), tr ("E"), tr ("S"), tr ("W")};
  for (int i = 0; i < 4; ++i)
    p.drawText (QRectF {centre + compass[i] - QPointF (line, line), QSizeF (2. * line, 2. * line)}
                , Qt::AlignCenter, names[i]);

  p.setPen (Qt::NoPen);
  p.setBrush (QColor {235, 235, 245});
  p.drawEllipse (centre, 4., 4.);
  for (auto const& spot : spots)
    {
      if (spot.km < 0.) continue;
      auto const at = place (spot.km, spot.azimuth);
      p.setPen (QPen {QColor {16, 16, 24}, 1.});
      p.setBrush (spot.snr > -99 ? snr_colour (spot.snr) : dim);
      p.drawEllipse (at, 5., 5.);
      dots_ << Dot {at, spot};
    }
}

void SpotsMap::mouseMoveEvent (QMouseEvent * event)
{
  Dot const * nearest = nullptr;
  double best = 10.;
  for (auto const& dot : dots_)
    {
      auto const d = dot.at - event->pos ();
      auto const away = std::hypot (d.x (), d.y ());
      if (away <= best)
        {
          best = away;
          nearest = &dot;
        }
    }
  if (!nearest)
    {
      QToolTip::hideText ();
      return;
    }
  auto const& s = nearest->spot;
  int const degrees = (qRound (s.azimuth / rad) + 360) % 360;
  QToolTip::showText (event->globalPos ()
                      , tr ("%1  %2\n%3 dB, %4 %5\n%6 at %7%8\n%9 UTC")
                      .arg (s.call, s.grid)
                      .arg (s.snr > -99 ? QString::number (s.snr) : QString {"?"})
                      .arg (s.band, s.mode
                            , miles_ ? tr ("%1 mi").arg (qRound (s.km / km_per_mile)) : tr ("%1 km").arg (qRound (s.km)))
                      .arg (degrees).arg (QChar (0xb0))
                      .arg (QDateTime::fromSecsSinceEpoch (s.when, Qt::UTC).toString ("hh:mm:ss"))
                      , this);
}
