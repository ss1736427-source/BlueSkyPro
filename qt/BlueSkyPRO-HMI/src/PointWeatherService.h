#pragma once

#include <QDateTime>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QVariantMap>

class QNetworkAccessManager;
class QNetworkReply;

// Informational model snapshot for an explicitly requested point. This is
// separate from route wind assessment and cannot authorize flight release.
class PointWeatherService final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)
    Q_PROPERTY(QVariantMap result READ result NOTIFY resultChanged)

public:
    explicit PointWeatherService(QObject *parent = nullptr, QNetworkAccessManager *network = nullptr);
    ~PointWeatherService() override;

    QString state() const { return m_state; }
    QString lastError() const { return m_error; }
    QVariantMap result() const { return m_result; }
    Q_INVOKABLE bool request(double latitude, double longitude);
    Q_INVOKABLE void clear();

signals:
    void stateChanged();
    void lastErrorChanged();
    void resultChanged();

private:
    void stop();
    void publish(const QString &state, const QString &error = {}, const QVariantMap &result = {});
    void accept(const QByteArray &body);

    QNetworkAccessManager *m_network;
    QPointer<QNetworkReply> m_reply;
    QTimer m_timer;
    QString m_state{QStringLiteral("IDLE")};
    QString m_error;
    QVariantMap m_result;
    double m_latitude{}, m_longitude{};
    QDateTime m_validUtc;
};
