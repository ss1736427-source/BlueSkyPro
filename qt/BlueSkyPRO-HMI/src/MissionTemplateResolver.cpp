#include "MissionTemplateResolver.h"
#include "MissionIntentOntology.h"
#include "MissionIntentNetwork.h"

#include <QRegularExpression>
#include <QVariantList>
#include <QStandardPaths>
#include <QDir>
#include <QFile>
#include <QLockFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QDateTime>
#include <QSet>
#include <QStringList>

namespace {
struct Rule {
    const char *id;
    const char *label;
    const char *patterns;
    const char *reason;
};

const Rule rules[] = {
    {"MT-01", "Картографирование территории", "картограф|карта местност|с[ъь]?емк[аи] территории|ортофотоплан|ортомозаик|топографическ.{0,15}(план|с[ъь]?емк)|map the area|mapping|terrain mapping|orthomosaic", "Указаны картографирование или съёмка территории."},
    {"MT-02", "3D-картография и реконструкция", "3d|3-д|трехмерн|фотограмметр|реконструкц.{0,15}(модел|геометр)|(?:облак|облачн).{0,12}точек|объемн.{0,12}модел|3d model|point cloud", "Указаны 3D-модель, фотограмметрия или реконструкция."},
    {"MT-03", "Инспекция объектов и инфраструктуры", "инспекц|(?:обследова|осмотр|проверить|проверка).{0,25}(мост|здан|линий|труб|инфраструктур|объект|опор|фасад|кровл|сооружен|кры[шс])|(?:здан|фасад|кровл|мост|сооружен).{0,35}(дефект|трещин|поврежден)|(?:выяв|поиск|обнаруж).{0,20}(дефект|трещин|поврежден)|infrastructure inspection|inspect the", "Указаны инспекция или обследование объекта."},
    {"MT-04", "Мониторинг строительства", "мониторинг.{0,15}строительств|стройплощадк|ход.{0,10}работ|прогресс.{0,10}стро|(?:контрол|отслеж|отслед|оцен).{0,25}(строительств|возведен|строительн.{0,8}работ)|construction progress|construction site", "Указан контроль строительных работ или площадки."},
    {"MT-05", "Мониторинг территории и периметра", "периметр|охрана территории|патрулирован|патрулировать|несанкционирован.{0,15}проникнов|границ.{0,10}участка|(?:контрол|наблюд).{0,20}(огражден|забор)|perimeter|site security|patrol", "Указаны периметр, патрулирование или охрана территории."},
    {"MT-06", "Поиск и спасение", "(?:поиск|найти|отыскать|разыскать|обнаружить).{0,30}(человек|людей|пострадавш|пропавш|турист|ребенк)|спасательн|поисково-спасательн|sar\\b|search and rescue|missing person", "Указаны поиск людей или поисково-спасательная операция."},
    {"MT-07", "Пожарный мониторинг и ЧС", "пожар|задымлен|чрезвычайн.{0,10}ситуац|очаг.{0,10}возгоран|(?:найти|выяв|обнаруж).{0,20}(возгоран|дым|горяч.{0,8}точк)|fire detection|wildfire|emergency response", "Указаны пожар, задымление или чрезвычайная ситуация."},
    {"MT-08", "Экологический и природный мониторинг", "эколог|загрязнен|лесн.{0,10}мониторинг|береговой мониторинг|состояни.{0,15}(леса|водоема|экосистем)|(?:наблюд|учет|подсчет).{0,20}(животн|птиц)|нефтян.{0,10}(пятн|разлив)|wildlife|environmental monitoring|habitat", "Указаны экологический мониторинг или наблюдение за природой."},
    {"MT-09", "Сельское хозяйство", "сельск.{0,10}хозяйств|агро|урожайн|посев|(?:поле|полей).{0,15}(осмотр|мониторинг)|(?:оцен|провер|выяв).{0,25}(всход|состояни.{0,12}культур|сорняк)|ndvi|crop monitoring|precision agriculture", "Указаны сельхозугодья, посевы или агромониторинг."},
    {"MT-10", "Доставка грузов", "(?:достав|перевез|перевоз|транспортир).{0,25}(груз|посыл|медикамент|товар|лекарств|оборудован|анализы)|cargo delivery|deliver supplies|medical delivery", "Указана доставка или перевозка груза."},
    {"MT-11", "Ретрансляция связи", "ретрансляц.{0,10}связ|усилени.{0,10}сигнал|радиопокрыти|связ.{0,10}в труднодоступ|(?:обеспеч|восстанов|расшир).{0,25}(радиосвяз|связь|покрытие сети)|communication relay|radio relay|network coverage", "Указана ретрансляция связи или расширение радиопокрытия."},
    {"MT-12", "Аэрофотосъёмка и медиапроизводство", "аэрофотос[ъь]?емк|видеос[ъь]?емк|кинематограф|медиапроизводств|(?:снять|снимать|записать|создать).{0,25}(видео|ролик|фильм|панорам)|рекламн.{0,12}(ролик|с[ъь]?емк)|aerial photography|cinematic|video shoot", "Указана фото-, видео- или медиасъёмка с воздуха."},
    {"MT-13", "C-UAS — обнаружение БПЛА", "обнаруж.{0,15}(чуж.{0,10}бпла|беспилотник|дрон)|сопровожд.{0,15}(бпла|беспилотник|дрон)|противодейств.{0,15}бпла|(?:выяв|найти|отслед).{0,25}(чуж.{0,10}бпла|неизвестн.{0,10}дрон|несанкционирован.{0,15}беспилотник)|c-uas|counter.?uas|detect.{0,15}(drone|uav)|track.{0,15}(drone|uav)", "Явно указаны обнаружение или сопровождение другого БПЛА."}
};

// Suppress only a lexical occurrence whose immediately preceding clause
// explicitly negates the action. A separate positive occurrence still counts.
bool isNegatedOccurrence(const QString &text, int matchStart)
{
    const QString prefix = text.left(matchStart).right(64).trimmed();
    // Match the complete negating phrase at the end of the preceding text.
    // Avoid relying on a Unicode word-boundary before Cyrillic "не".
    static const QRegularExpression negation(
        QStringLiteral("(?:^|[\\s,;:])(?:не(?:\\s+(?:нужно|надо|требуется|следует|планируется))?"
                       "|без(?:\\s+необходимости)?"
                       "|исключить)$"),
        QRegularExpression::CaseInsensitiveOption);
    return negation.match(prefix).hasMatch();
}

bool hasPositiveMatch(const QString &text, const QRegularExpression &expression)
{
    auto matches = expression.globalMatch(text);
    while (matches.hasNext()) {
        const auto match = matches.next();
        if (!isNegatedOccurrence(text, match.capturedStart()))
            return true;
    }
    return false;
}

// Versioned action/object ontology. Match within a clause, not across unrelated tasks.
QVariantList interpretIntent(const QString &normalized)
{
    QVariantList facts;
    const auto clauses = normalized.split(QRegularExpression(QStringLiteral("[,;.!?]|\\s+(?:но|затем|после чего)\\s+")), Qt::SkipEmptyParts);
    for (const auto &clause : clauses) {
        for (const auto &relation : MissionIntentOntology::ontology) {
            const QRegularExpression action(QString::fromUtf8(relation.actionPattern));
            const QRegularExpression object(QString::fromUtf8(relation.objectPattern));
            if (!hasPositiveMatch(clause, action) || !hasPositiveMatch(clause, object)) continue;
            facts.append(QVariantMap{
                {QStringLiteral("action"), QString::fromLatin1(relation.action)},
                {QStringLiteral("objectCategory"), QString::fromLatin1(relation.object)},
                {QStringLiteral("templateId"), QString::fromLatin1(relation.id)}
            });
        }
    }
    return facts;
}
}

namespace {
QString feedbackPath()
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    if (dir.isEmpty() || !QDir().mkpath(dir)) return {};
    return QDir(dir).filePath(QStringLiteral("mission-intent-feedback-v1.jsonl"));
}
QString normalizeIntent(const QString &text)
{
    return text.toCaseFolded().replace(QChar(0x0451), QChar(0x0435)).simplified();
}
// Exact normalized intent only: never generalize unvalidated operator preferences.
QJsonArray learnedIntent(const QString &normalized)
{
    if (normalized.isEmpty()) return {};
    const QString path = feedbackPath();
    if (path.isEmpty()) return {};
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly) || file.size() > 16 * 1024 * 1024) return {};
    QJsonArray agreed;
    QSet<QString> dates;
    while (!file.atEnd()) {
        const auto doc = QJsonDocument::fromJson(file.readLine());
        if (!doc.isObject()) continue;
        const auto e = doc.object();
        if (e.value(QStringLiteral("schema")).toInt() != 1 ||
            e.value(QStringLiteral("source")).toString() != QStringLiteral("OPERATOR_CONFIRMATION") ||
            e.value(QStringLiteral("status")).toString() != QStringLiteral("CANDIDATE") ||
            e.value(QStringLiteral("normalized")).toString() != normalized ||
            normalizeIntent(e.value(QStringLiteral("task")).toString()) != normalized) continue;
        const auto ids = e.value(QStringLiteral("confirmed")).toArray();
        if (ids.isEmpty()) continue;
        QSet<QString> unique;
        for (const auto &v : ids) {
            for (const Rule &rule : rules)
                if (v.toString() == QString::fromLatin1(rule.id)) unique.insert(v.toString());
        }
        if (unique.size() != ids.size()) continue;
        const auto utc = QDateTime::fromString(e.value(QStringLiteral("utc")).toString(), Qt::ISODateWithMs);
        if (!utc.isValid()) continue;
        if (!agreed.isEmpty() && agreed != ids) return {};
        agreed = ids;
        dates.insert(utc.toUTC().date().toString(Qt::ISODate));
    }
    // Repeated agreement on separate UTC days; not a verified safety rule.
    return dates.size() >= 2 ? agreed : QJsonArray{};
}

QJsonArray canonicalIds(const QVariantList &ids)
{
    QJsonArray out;
    for (const Rule &rule : rules) {
        const QString id = QString::fromLatin1(rule.id);
        for (const QVariant &v : ids) {
            if (v.toString() == id) { out.append(id); break; }
        }
    }
    return out;
}
}

bool MissionTemplateResolver::recordFeedback(const QString &taskText, const QVariantList &suggested, const QVariantList &confirmed) const
{
    const QString normalized = normalizeIntent(taskText);
    const auto accepted = canonicalIds(confirmed);
    if (normalized.isEmpty() || normalized.size() > 8192 || accepted.isEmpty()) return false;
    const QString path = feedbackPath();
    if (path.isEmpty()) return false;
    QLockFile lock(path + QStringLiteral(".lock"));
    if (!lock.tryLock(0)) return false;
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Append)) return false;
    const QJsonObject entry{
        {QStringLiteral("schema"), 1},
        {QStringLiteral("utc"), QDateTime::currentDateTimeUtc().toString(Qt::ISODateWithMs)},
        {QStringLiteral("task"), taskText},
        {QStringLiteral("normalized"), normalized},
        {QStringLiteral("suggested"), canonicalIds(suggested)},
        {QStringLiteral("confirmed"), accepted},
        {QStringLiteral("status"), QStringLiteral("CANDIDATE")},
        {QStringLiteral("source"), QStringLiteral("OPERATOR_CONFIRMATION")}
    };
    const QByteArray line = QJsonDocument(entry).toJson(QJsonDocument::Compact) + '\n';
    return file.write(line) == line.size() && file.flush();
}

MissionTemplateResolver::MissionTemplateResolver(QObject *parent)
    : QObject(parent)
{
}

QVariantMap MissionTemplateResolver::resolve(const QString &taskText) const
{
    const QString normalized = normalizeIntent(taskText);
    QVariantList recommendations;
    const auto intentFacts = interpretIntent(normalized);

    if (!normalized.isEmpty()) {
        for (const Rule &rule : rules) {
            const QRegularExpression expression(
                QString::fromUtf8(rule.patterns),
                QRegularExpression::CaseInsensitiveOption);
            bool ontologyMatch = false;
            for (const auto &fact : intentFacts)
                if (fact.toMap().value(QStringLiteral("templateId")).toString() == QString::fromLatin1(rule.id)) ontologyMatch = true;
            if (!ontologyMatch && !hasPositiveMatch(normalized, expression))
                continue;

            QVariantMap item;
            item.insert(QStringLiteral("templateId"), QString::fromLatin1(rule.id));
            item.insert(QStringLiteral("label"), QString::fromUtf8(rule.label));
            item.insert(QStringLiteral("reason"), QString::fromUtf8(rule.reason));
            item.insert(QStringLiteral("matchLevel"), ontologyMatch ? QStringLiteral("ONTOLOGY_RELATION") : QStringLiteral("INTENT_RULE"));
            recommendations.append(item);
        }
    }

    // Learned preferences may fill a knowledge gap, never override explicit rules.
    bool usedExperience = false;
    if (recommendations.isEmpty()) {
        const auto learned = learnedIntent(normalized);
        for (const Rule &rule : rules) {
            const QString id = QString::fromLatin1(rule.id);
            if (!learned.contains(QJsonValue(id))) continue;
            recommendations.append(QVariantMap{
                {QStringLiteral("templateId"), id},
                {QStringLiteral("label"), QString::fromUtf8(rule.label)},
                {QStringLiteral("reason"), QStringLiteral("Повторно подтвержденный выбор оператора для идентичной задачи.")},
                {QStringLiteral("matchLevel"), QStringLiteral("OPERATOR_EXPERIENCE")}
            });
            usedExperience = true;
        }
    }
    // Contextual alternatives are not automatic selections.
    QVariantList alternatives;
    QString prompt;
    if (recommendations.isEmpty()) {
        const QRegularExpression observation(QStringLiteral("(?:наблюд|мониторинг|контрол).{0,30}(?:объект|здан|сооружен)"));
        if (hasPositiveMatch(normalized, observation)) {
            for (const Rule &rule : rules) {
                const QString id = QString::fromLatin1(rule.id);
                if (id != QStringLiteral("MT-03") && id != QStringLiteral("MT-04") && id != QStringLiteral("MT-05")) continue;
                alternatives.append(QVariantMap{
                    {QStringLiteral("templateId"), id},
                    {QStringLiteral("label"), QString::fromUtf8(rule.label)},
                    {QStringLiteral("matchLevel"), QStringLiteral("CONTEXT_ALTERNATIVE")}
                });
            }
            prompt = QStringLiteral("Что контролировать: техническое состояние объекта, ход строительства или безопасность территории?");
        } else {
            prompt = QStringLiteral("Уточните цель миссии: что требуется обследовать, измерить, обнаружить или доставить?");
        }
    }
    // Independent local inference. Unconfirmed suggestions stay in the
    // existing alternatives UI, never in the auto-selected set.
    static const QRegularExpression negated(QStringLiteral(
        "(?:^|[\\s,;:])(?:не|нет|без|исключить|отмена|not|no|without|avoid|never|don't|do not)(?:$|[\\s,;:])"));
    static const QRegularExpression split(QStringLiteral(
        "[,;.!?]+|\\s+(?:и|или|затем|and|or|then)\\s+"));
    bool neural = false;
    if (!usedExperience && normalized.size()<=512 && !negated.match(normalized).hasMatch()) {
        const auto parts = normalized.split(split, Qt::SkipEmptyParts);
        QStringList questions;
        auto suggest = [&](int id) {
            const auto& rule = rules[id-1];
            const auto key = QString::fromLatin1(rule.id);
            for (const auto& a : alternatives)
                if (a.toMap().value(QStringLiteral("templateId")).toString()==key) return;
            alternatives.append(QVariantMap{
                {QStringLiteral("templateId"), key},
                {QStringLiteral("label"), QString::fromUtf8(rule.label)},
                {QStringLiteral("matchLevel"), QStringLiteral("LOCAL_NEURAL_ADVISORY")}
            });
        };
        for (const auto& part : parts) {
            const int id = MissionIntentNetwork::predict(part.trimmed().toStdU16String());
            if (id==14) {
                questions << QStringLiteral("Нужен осмотр газопровода или измерение утечки газоанализатором?");
            } else if (id==15) {
                questions << QStringLiteral("Нужна карта участка или геофизическая разведка? Отдельного шаблона разведки нет.");
            } else if (id==17) {
                questions << QStringLiteral("Нужна оценка посевов или внесение препарата? Опрыскивание требует отдельного оборудования.");
            } else if (recommendations.isEmpty() && alternatives.isEmpty() && id==16) {
                suggest(3); suggest(4); suggest(5);
                questions << QStringLiteral("Уточните цель наблюдения — состояние объекта, ход строительства или охрана территории?");
            } else if (id>=1 && id<=13 && recommendations.isEmpty()
                       && (alternatives.isEmpty() || !questions.isEmpty())) {
                suggest(id);
                questions << QStringLiteral("Подтвердите шаблон «%1».").arg(QString::fromUtf8(rules[id-1].label));
            }
        }
        if (!questions.isEmpty()) {
            neural = true;
            alternatives.append(recommendations);
            recommendations.clear();
            questions.removeDuplicates();
            prompt = questions.join(QLatin1Char(' '));
        }
    }
    const bool needsClarification = recommendations.isEmpty();
    return {
        {QStringLiteral("recommendations"), recommendations},
        {QStringLiteral("needsClarification"), needsClarification},
        {QStringLiteral("alternatives"), alternatives},
        {QStringLiteral("intentFacts"), intentFacts},
        {QStringLiteral("ontologyVersion"), MissionIntentOntology::version},
        {QStringLiteral("clarificationPrompt"),
         prompt},
        {QStringLiteral("method"), neural ? QStringLiteral("local-char-mlp-v1") : usedExperience ? QStringLiteral("operator-experience-exact-v1") : QStringLiteral("explainable-intent-rules-v2")},
        {QStringLiteral("operatorConfirmationRequired"), true},
        {QStringLiteral("flightReleaseEligible"), false}
    };
}
