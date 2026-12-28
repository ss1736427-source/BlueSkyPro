#pragma once

#include <QObject>
#include <QVariantMap>

class SilTransitService final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap result READ result NOTIFY resultChanged)
public:
    explicit SilTransitService(QObject *parent=nullptr) : QObject(parent) {}
    QVariantMap result() const { return m_result; }
    Q_INVOKABLE void request(const QVariantMap &input, const QString &apiKey);
signals:
    void resultChanged();
private:
    QObject *m_job=nullptr;
    QVariantMap m_result;
};
