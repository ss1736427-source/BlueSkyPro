#include "MissionTemplateResolver.h"
#include "MissionIntentOntology.h"
#include "MissionIntentNetwork.h"
#include "MissionTaskModuleAdvice.h"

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
#include <map>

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

namespace {
QVariantMap resolveClause(const QString &normalized, bool allowExperience)
{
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
    if (recommendations.isEmpty() && allowExperience && !normalized.isEmpty()) {
        const int predicted = MissionIntentNetwork::predict(normalized.toStdU16String());
        const auto learned = (predicted==14 || predicted==15 || predicted==17) ? QJsonArray{} : learnedIntent(normalized);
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
                    {QStringLiteral("reason"), QStringLiteral("Возможная цель наблюдения; требуется уточнение.")},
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
    bool neural = false;
    if (!usedExperience && normalized.size()<=512 && !negated.match(normalized).hasMatch()) {
        const QStringList parts{normalized};
        QStringList questions;
        auto suggest = [&](int id) {
            const auto& rule = rules[id-1];
            const auto key = QString::fromLatin1(rule.id);
            for (const auto& a : alternatives)
                if (a.toMap().value(QStringLiteral("templateId")).toString()==key) return;
            alternatives.append(QVariantMap{
                {QStringLiteral("templateId"), key},
                {QStringLiteral("label"), QString::fromUtf8(rule.label)},
                {QStringLiteral("reason"), QString::fromUtf8(rule.reason)},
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

// Preserve independent objectives and polarity before inference. Do not apply
// lexical or learned matches across a negated clause or a relative qualifier.
struct Clause { QString text; bool excluded=false; bool alternative=false; bool adjunct=false; };
bool matches(const QString &text, const QString &pattern)
{
    return QRegularExpression(pattern, QRegularExpression::CaseInsensitiveOption).match(text).hasMatch();
}
bool isNegativeClause(const QString &text)
{
    // Numeric bounds such as "не выше" are constraints, not negated objectives.
    return matches(text,QStringLiteral(
        "(?:^|\\s)(?:не(?!\\s+(?:менее|более|выше|ниже|дальше|ближе|позднее|ранее)(?:\\s|$))|без|исключить|отмена|not|no|without|avoid|never|don't)(?:\\s|$)"));
}
bool isAdjunct(const QString &text)
{
    return matches(text,QStringLiteral("^(?:где|котор[а-я]+|в район[еа]|рядом с)\\s"))
        || matches(text,QStringLiteral("^(?:(?:задействовать|использовать|назначить)\\s+)?(?:два|двух|три|трех|четыре|несколько|[2-9]|[1-9][0-9]+)\\s+(?:бпла|бвс|дрон[а-я]*|беспилотник[а-я]*)(?:\\s+для\\s+миссии)?$"))
        || matches(text,QStringLiteral("^(?:на высоте|площадью|срок|дедлайн|до\\s+\\d|не позднее|к\\s+\\d|обязательн[а-я]+\\s+точк|с резервом)"))
        || matches(text,QStringLiteral("^(?:сделать|получить|выполнить|снять|зафиксировать|подготовить)?\\s*(?:снимк|фотофиксац|фотограф).{0,70}(?:поврежден|дефект|трещин|коррози)"));
}
bool independentAction(const QString &text)
{
    return matches(text,QStringLiteral(
        "^(?:требуется\\s+|необходимо\\s+|нужно\\s+)?(?:провер|осмотр|обслед|инспекц|диагност|созда|постро|сделать|получить|найти|выяв|обнаруж|отслед|проконтрол|контрол|оцен|достав|перевез|снять|записать|организ|обеспеч|развед|поиск|картограф|мониторинг|патрулир|3d|3-д|трехмерн|доставка|ретрансляц|inspect|deliver|search|map|build|create)"));
}
QList<Clause> decompose(const QString &taskText)
{
    QList<Clause> result;
    // Keep original line separators (the tablet keyboard emits line breaks).
    const QString folded=taskText.toCaseFolded().replace(QChar(0x0451),QChar(0x0435));
    const QRegularExpression boundary(QStringLiteral(
        "(?:[;!?\\n\\r]+|(?<!\\d)[,.]|[,.](?!\\d))|\\s+(?:и|или|но|затем|после чего|and|or|then|but)\\s+|\\s+(?=без\\s|не\\s+(?:нужно|надо|требуется|следует)\\s)"));
    int start=0;
    bool choice=false;
    bool joined=false;
    bool previousNegative=false;
    auto append=[&](const QString &raw) {
        const QString value=normalizeIntent(raw);
        if (value.isEmpty()) return;
        const bool explicitPositive=matches(value,QStringLiteral("^(?:требуется|нужно|необходимо|следует|нужен|нужна)\\s"));
        const bool excluded=isNegativeClause(value) || (joined && previousNegative && !explicitPositive);
        result.append(Clause{value,excluded,choice,isAdjunct(value)});
        previousNegative=excluded;
        choice=false;
    };
    auto it=boundary.globalMatch(folded);
    while (it.hasNext()) {
        const auto sep=it.next();
        append(folded.mid(start,sep.capturedStart()-start));
        const QString link=sep.captured().trimmed();
        if (link==QStringLiteral("или") || link==QStringLiteral("or")) choice=true;
        joined=choice || link==QStringLiteral("и") || link==QStringLiteral("and");
        start=sep.capturedEnd();
    }
    append(folded.mid(start));
    return result;
}

int templateNumber(const QString &id)
{
    if (!id.startsWith(QStringLiteral("MT-")) || id.size()!=5) return 0;
    bool ok=false;
    const int number=id.mid(3).toInt(&ok);
    return ok && number>=1 && number<=13 ? number : 0;
}
QString moduleId(int id) { return QStringLiteral("TM-%1").arg(id,2,10,QLatin1Char('0')); }
QString templateId(int id) { return QStringLiteral("MT-%1").arg(id,2,10,QLatin1Char('0')); }

void collectFacts(const QString &text, std::set<MissionTaskModuleAdvice::Fact> &facts)
{
    using F=MissionTaskModuleAdvice::Fact;
    auto add=[&](F f,const char *pattern) { if (matches(text,QString::fromUtf8(pattern))) facts.insert(f); };
    add(F::Area,"(?:покрыт|съемк|снять|обследова).{0,18}(?:площад|территор)|площадью|полигон");
    add(F::Corridor,"лэп|электропередач|провод.{0,28}лини|лини.{0,28}провод|трубопровод|автодорог|железнодорож|коридор|вдоль.{0,20}(?:линии|трассы|дороги)");
    add(F::PointRoute,"по маршрутным точкам|по заданным точкам|между.{0,25}площадк");
    add(F::MandatoryPoint,"обязательн.{0,20}точк");
    add(F::AroundObject,"вокруг.{0,18}(?:объект|здан|башн)|круговой обзор|облететь вокруг");
    add(F::Surface,"фасад|вертикальн.{0,15}поверхност|по поверхности|съемка поверхности");
    add(F::Transect,"трансект|поперечн.{0,15}профил");
    add(F::Detail,"дефект|поврежден|трещин|коррози|обрыв.{0,15}провод|детальн.{0,15}съемк");
    add(F::Product,"снимк|фотофиксац|фотограф|ортофотоплан|облако точек|3d-модел|отчет");
    add(F::Deadline,"к\\s+\\d{1,2}:\\d{2}|(?:до|не позднее)\\s+\\d{1,2}:\\d{2}|срок|дедлайн|за\\s+\\d+\\s+(?:минут|час)");
    add(F::Repeat,"повторн.{0,18}(?:мониторинг|наблюден)|кажд.{0,12}(?:день|час|недел)");
    add(F::Reacquire,"повторн.{0,18}(?:съемк|сбор данных)|переснять|доснять");
    if (!matches(text,QStringLiteral("(?:обнаруж|выяв|отслед|найти|сопровожд).{0,35}(?:бпла|бвс|дрон|беспилотник)"))
            || matches(text,QStringLiteral("(?:задействовать|назначить|использовать).{0,25}(?:бпла|бвс|дрон|беспилотник)")))
        add(F::MultiUav,"(?:два|двух|три|трех|четыре|несколько|[2-9]|[1-9][0-9]+)\\s+(?:бпла|бвс|дрон|беспилотник)|групп.{0,12}(?:бпла|бвс|дрон)");
}

void mergeItem(QVariantList &items, QVariantMap item, const QString &clause)
{
    const auto id=item.value(QStringLiteral("templateId"));
    for (int i=0;i<items.size();++i) {
        auto e=items[i].toMap();
        if (e.value(QStringLiteral("templateId"))!=id) continue;
        auto sources=e.value(QStringLiteral("sourceClauses")).toStringList();
        if (!sources.contains(clause)) sources.append(clause);
        e.insert(QStringLiteral("sourceClauses"),sources);
        items[i]=e;
        return;
    }
    if (!item.contains(QStringLiteral("sourceClauses")))
        item.insert(QStringLiteral("sourceClauses"),QStringList{clause});
    items.append(item);
}
bool hasId(const QVariantList &list,const QVariant &id)
{
    for (const auto &entry:list)
        if (entry.toMap().value(QStringLiteral("templateId"))==id) return true;
    return false;
}

// Build advice only for the selected template IDs. Explicit task requirements
// belonging to a different, rejected candidate are not imported into the plan.
QVariantMap buildModuleAdvice(const QString &taskText,const QVariantList &templateIds)
{
    const auto canonical=canonicalIds(templateIds);
    std::vector<int> selected;
    std::set<int> selectedSet;
    for (const auto &v:canonical) {
        const int number=templateNumber(v.toString());
        if (number && selectedSet.insert(number).second) selected.push_back(number);
    }
    if (taskText.size()>8192)
        return {{QStringLiteral("modules"),QVariantList{}},
                {QStringLiteral("compatibilityStatus"),QStringLiteral("INPUT_REQUIRES_REVIEW")},
                {QStringLiteral("flightReleaseEligible"),false}};
    const auto parts=decompose(taskText);
    if (parts.size()>64)
        return {{QStringLiteral("modules"),QVariantList{}},
                {QStringLiteral("compatibilityStatus"),QStringLiteral("INPUT_REQUIRES_REVIEW")},
                {QStringLiteral("flightReleaseEligible"),false}};
    std::set<MissionTaskModuleAdvice::Fact> facts;
    std::map<MissionTaskModuleAdvice::Fact,QStringList> factSources;
    if (!selected.empty()) for (const auto &clause:parts) {
        if (clause.excluded) continue;
        auto part=resolveClause(clause.text,false);
        auto candidates=part.value(QStringLiteral("recommendations")).toList();
        candidates.append(part.value(QStringLiteral("alternatives")).toList());
        bool relevant=clause.adjunct || candidates.isEmpty();
        for (const auto &candidate:candidates)
            if (selectedSet.count(templateNumber(candidate.toMap().value(QStringLiteral("templateId")).toString()))) relevant=true;
        if (relevant) {
            std::set<MissionTaskModuleAdvice::Fact> localFacts;
            collectFacts(clause.text,localFacts);
            for (const auto fact:localFacts) {
                facts.insert(fact);
                if (!factSources[fact].contains(clause.text)) factSources[fact].append(clause.text);
            }
        }
    }
    const auto advice=MissionTaskModuleAdvice::recommend(selected,facts);
    QVariantList modules;
    for (const auto &e:advice.modules) {
        const auto &d=MissionTaskModuleAdvice::definition(e.id);
        QStringList sourceIds;
        for (const int mt:e.templateIds) sourceIds.append(templateId(mt));
        QStringList sources;
        for (const auto fact:e.facts) sources.append(factSources[fact]);
        sources.removeDuplicates();
        modules.append(QVariantMap{
            {QStringLiteral("moduleId"),moduleId(e.id)},
            {QStringLiteral("label"),QString::fromUtf8(d.name)},
            {QStringLiteral("reason"),QString::fromUtf8(d.reason)},
            {QStringLiteral("phase"),QString::fromLatin1(d.phase)},
            {QStringLiteral("templateIds"),sourceIds},
            {QStringLiteral("sourceClauses"),sources},
            {QStringLiteral("source"),e.systemDerived ? QStringLiteral("SYSTEM_DERIVED_FROM_TASK") : QStringLiteral("TEMPLATE")},
            {QStringLiteral("status"),e.id==13 ? QStringLiteral("UNSUPPORTED_MULTI_UAV") : QStringLiteral("REQUIREMENT_ONLY")}
        });
    }
    return {{QStringLiteral("modules"),modules},
            {QStringLiteral("selectedTemplateIds"),canonical.toVariantList()},
            {QStringLiteral("version"),MissionTaskModuleAdvice::version},
            {QStringLiteral("compatibilityStatus"), selected.empty() ? QStringLiteral("NO_SELECTION") :
                advice.multipleAircraftRequested ? QStringLiteral("MULTI_UAV_NOT_ADMITTED") : QStringLiteral("PENDING_VEHICLE_PAYLOAD_AND_CONSTRAINT_VALIDATION")},
            {QStringLiteral("operatorConfirmationRequired"),true},
            {QStringLiteral("flightReleaseEligible"),false}};
}
} // namespace

QVariantMap MissionTemplateResolver::moduleAdvice(const QString &taskText,const QVariantList &templateIds) const
{
    return buildModuleAdvice(taskText,templateIds);
}

QVariantMap MissionTemplateResolver::resolve(const QString &taskText) const
{
    QVariantList recommendations,alternatives,intentFacts,objectives;
    QStringList questions;
    bool choice=false,neural=false,experience=false;
    const auto parts=decompose(taskText.left(8192));
    const bool oversized=taskText.size()>8192 || parts.size()>64;
    if (oversized) return {
        {QStringLiteral("recommendations"),QVariantList{}},
        {QStringLiteral("alternatives"),QVariantList{}},
        {QStringLiteral("objectives"),QVariantList{}},
        {QStringLiteral("needsClarification"),true},
        {QStringLiteral("clarificationPrompt"),QStringLiteral("Сократите задание: до 8192 символов и 64 смысловых частей.")},
        {QStringLiteral("moduleAdvice"),QVariantMap{{QStringLiteral("modules"),QVariantList{}},
            {QStringLiteral("compatibilityStatus"),QStringLiteral("INPUT_REQUIRES_REVIEW")}}},
        {QStringLiteral("operatorConfirmationRequired"),true},
        {QStringLiteral("flightReleaseEligible"),false}};
    for (const auto &clause:parts) {
        choice=choice||clause.alternative;
        QVariantMap objective{{QStringLiteral("text"),clause.text}};
        if (clause.excluded) {
            objective.insert(QStringLiteral("status"),QStringLiteral("EXCLUDED_OR_NEGATED"));
            objectives.append(objective);
            continue;
        }
        if (clause.adjunct) {
            objective.insert(QStringLiteral("status"),QStringLiteral("CONTEXT_OR_DELIVERABLE"));
            objectives.append(objective);
            continue;
        }
        const auto part=resolveClause(clause.text,parts.size()==1 && !oversized);
        const auto rec=part.value(QStringLiteral("recommendations")).toList();
        const auto alt=part.value(QStringLiteral("alternatives")).toList();
        const QString method=part.value(QStringLiteral("method")).toString();
        neural=neural || method==QStringLiteral("local-char-mlp-v1");
        experience=experience || method==QStringLiteral("operator-experience-exact-v1");
        intentFacts.append(part.value(QStringLiteral("intentFacts")).toList());
        for (const auto &entry:rec) mergeItem(recommendations,entry.toMap(),clause.text);
        for (const auto &entry:alt) mergeItem(alternatives,entry.toMap(),clause.text);
        objective.insert(QStringLiteral("status"),!rec.isEmpty() ? QStringLiteral("MATCHED") :
                         !alt.isEmpty() ? QStringLiteral("ADVISORY") : QStringLiteral("UNRESOLVED"));
        QVariantList candidates;
        for (const auto &entry:rec) candidates.append(entry.toMap().value(QStringLiteral("templateId")));
        for (const auto &entry:alt) candidates.append(entry.toMap().value(QStringLiteral("templateId")));
        objective.insert(QStringLiteral("templateIds"),candidates);
        objectives.append(objective);
        if (part.value(QStringLiteral("needsClarification")).toBool()) {
            // Keep targeted questions; do not make a noun continuation an
            // independent unresolved objective just because a conjunction split it.
            const QString prompt=part.value(QStringLiteral("clarificationPrompt")).toString();
            bool alreadyCovered=!alt.isEmpty();
            for (const auto &entry:alt)
                if (!hasId(recommendations,entry.toMap().value(QStringLiteral("templateId")))) alreadyCovered=false;
            if (!alreadyCovered && (!alt.isEmpty() || method==QStringLiteral("local-char-mlp-v1")
                    || parts.size()==1 || independentAction(clause.text)))
                questions.append(prompt);
        }
    }
    // Distinct alternatives remain on screen beside deterministic matches.
    // Explicit OR is not a combined mission; require the operator to select.
    if (choice) {
        for (const auto &entry:recommendations) {
            auto item=entry.toMap();
            const auto sources=item.value(QStringLiteral("sourceClauses")).toStringList();
            for (const auto &source:sources) mergeItem(alternatives,item,source);
        }
        recommendations.clear();
        questions.prepend(QStringLiteral("Выберите требуемый вариант; «или» не означает выполнение обеих задач."));
    } else {
        for (int i=alternatives.size()-1;i>=0;--i)
            if (hasId(recommendations,alternatives[i].toMap().value(QStringLiteral("templateId")))) alternatives.removeAt(i);
    }
    if (!recommendations.isEmpty() && alternatives.isEmpty() && !choice) {
        for (int i=questions.size()-1;i>=0;--i)
            if (questions[i].startsWith(QStringLiteral("Подтвердите шаблон"))) questions.removeAt(i);
    }
    // An unknown or purely negated request cannot create an automatic selection.
    if (recommendations.isEmpty() && alternatives.isEmpty() && questions.isEmpty())
        questions.append(QStringLiteral("Уточните положительную цель миссии: что нужно обследовать, измерить, обнаружить или доставить?"));
    questions.removeAll(QString());
    questions.removeDuplicates();
    QVariantList selected;
    for (const auto &entry:recommendations) selected.append(entry.toMap().value(QStringLiteral("templateId")));
    return {{QStringLiteral("recommendations"),recommendations},
            {QStringLiteral("alternatives"),alternatives},
            {QStringLiteral("objectives"),objectives},
            {QStringLiteral("intentFacts"),intentFacts},
            {QStringLiteral("ontologyVersion"),MissionIntentOntology::version},
            {QStringLiteral("needsClarification"),!questions.isEmpty() || recommendations.isEmpty() || !alternatives.isEmpty()},
            {QStringLiteral("clarificationPrompt"),questions.join(QLatin1Char(' '))},
            {QStringLiteral("method"),neural ? QStringLiteral("local-char-mlp-v1") : experience ? QStringLiteral("operator-experience-exact-v1") : QStringLiteral("explainable-intent-rules-v2")},
            {QStringLiteral("moduleAdvice"),buildModuleAdvice(taskText.left(8192),selected)},
            {QStringLiteral("operatorConfirmationRequired"),true},
            {QStringLiteral("flightReleaseEligible"),false}};
}
