#ifndef SPOTS_MAP_H
#define SPOTS_MAP_H

// Who is hearing me: a live map of the PSK Reporter spots of my signal, centred
// on my grid. After the Spots Map of JS8Call Subspace Edition (GPLv3).
//
// Spots arrive within seconds from PSK Reporter's MQTT feed. The last hour's
// are fetched once, when the map is first opened. Nothing is asked of PSK
// Reporter until then.

#include <QDateTime>
#include <QHash>
#include <QPointF>
#include <QString>
#include <QTimer>
#include <QVector>
#include <QWidget>

class MqttClient;
class MultiSettings;
class QComboBox;
class QNetworkAccessManager;

class SpotsMap final
  : public QWidget
{
  Q_OBJECT

public:
  explicit SpotsMap (MultiSettings *, QWidget * parent = nullptr);

  void set_station (QString const& call, QString const& grid);
  void set_band (QString const& band);
  void set_miles (bool);
  void save_settings ();

  static bool grid_to_lat_lon (QString const& grid, double * lat, double * lon);

protected:
  void showEvent (QShowEvent *) override;
  void paintEvent (QPaintEvent *) override;
  void mouseMoveEvent (QMouseEvent *) override;

private:
  struct Spot
  {
    QString call, grid, band, mode;
    int snr;
    qint64 when;                // seconds since the epoch
    double km, azimuth;         // from my grid, azimuth in radians
  };
  struct Dot
  {
    QPointF at;
    Spot spot;
  };

  void subscribe ();
  void fetch_history ();
  void add (Spot);
  void locate (Spot *) const;
  void message (QString const& topic, QByteArray const& payload);
  QVector<Spot> shown () const;

  MultiSettings * settings_;
  MqttClient * feed_;
  QNetworkAccessManager * network_;
  QComboBox * period_;
  QComboBox * bands_;
  QTimer refresh_;
  QString call_, grid_, band_, state_;
  double lat_, lon_;
  bool located_, miles_, started_;
  qint64 history_fetched_;
  QHash<QString, Spot> spots_;  // the latest for each station and band
  QVector<Dot> dots_;
};

#endif
