#pragma once

#include <QObject>
#include <QVariantMap>
#include <QVariantList>

class MissionTemplateResolver final : public QObject
{
    Q_OBJECT

public:
    explicit MissionTemplateResolver(QObject *parent = nullptr);

    // Recommendations only; never validates flight safety or feasibility.
    Q_INVOKABLE QVariantMap resolve(const QString &taskText) const;
    Q_INVOKABLE QVariantMap moduleAdvice(const QString &taskText, const QVariantList &templateIds) const;
    Q_INVOKABLE bool recordFeedback(const QString &taskText, const QVariantList &suggested, const QVariantList &confirmed) const;
};
