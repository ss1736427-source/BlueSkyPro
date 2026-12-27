#include "MissionTemplateResolver.h"

#include <QCoreApplication>
#include <QVariantList>
#include <QSet>
#include <cstdio>

namespace {
bool check(bool condition, const char *message)
{
    if (condition)
        return true;
    std::fprintf(stderr, "FAIL: %s\\n", message);
    return false;
}

bool containsTemplate(const QVariantMap &result, const QString &id)
{
    const QVariantList recommendations =
        result.value(QStringLiteral("recommendations")).toList();
    for (const QVariant &entry : recommendations) {
        if (entry.toMap().value(QStringLiteral("templateId")).toString() == id)
            return true;
    }
    return false;
}
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    MissionTemplateResolver resolver;
    bool ok = true;
    for (const auto* text : {"обследование на предмет утечки газа", "поиск группы",
             "разведка полезных ископаемых", "обследование территории", "обработка полей",
             "доставка", "наблюдение", "lost hikers", "methane leak"}) {
        const auto result = resolver.resolve(QString::fromUtf8(text));
        ok &= check(result.value(QStringLiteral("operatorConfirmationRequired")).toBool()
            && !result.value(QStringLiteral("flightReleaseEligible")).toBool()
            && (result.value(QStringLiteral("method")).toString()==QStringLiteral("local-char-mlp-v1")
                || !result.value(QStringLiteral("recommendations")).toList().isEmpty()), text);
    }
    const auto combined = resolver.resolve(QStringLiteral("доставка и поиск группы"));
    ok &= check(combined.value(QStringLiteral("alternatives")).toList().size()==2
        && combined.value(QStringLiteral("needsClarification")).toBool(), "two advisory intents");
    const auto negative = resolver.resolve(QStringLiteral("без доставки"));
    ok &= check(negative.value(QStringLiteral("alternatives")).toList().isEmpty(), "negation");

    const struct { const char *text; const char *id; } cases[] = {
        {"Картографирование территории", "MT-01"},
        {"Создать 3D модель здания", "MT-02"},
        {"Инспекция моста", "MT-03"},
        {"Мониторинг строительства", "MT-04"},
        {"Патрулирование периметра", "MT-05"},
        {"Поиск пропавшего человека", "MT-06"},
        {"Обнаружить пожар", "MT-07"},
        {"Экологический мониторинг леса", "MT-08"},
        {"Мониторинг посевов", "MT-09"},
        {"Доставка медикаментов", "MT-10"},
        {"Ретрансляция связи в зоне работ", "MT-11"},
        {"Аэрофотосъёмка объекта", "MT-12"},
        {"Обнаружение чужого БПЛА", "MT-13"}
    };

    for (const auto &testCase : cases) {
        const QVariantMap result = resolver.resolve(QString::fromUtf8(testCase.text));
        const QString id = QString::fromLatin1(testCase.id);
        ok &= check(containsTemplate(result, id), testCase.text);
        ok &= check(result.value(QStringLiteral("operatorConfirmationRequired")).toBool(),
                    "operator confirmation must remain required");
        ok &= check(!result.value(QStringLiteral("flightReleaseEligible")).toBool(),
                    "lexical recommendation must never release a flight");
    }

    const struct { const char *text; const char *id; } intentCases[] = {
        {"Получить ортофотоплан участка", "MT-01"},
        {"Построить облако точек здания", "MT-02"},
        {"Проверить фасад на наличие трещин", "MT-03"},
        {"Отследить ход возведения здания", "MT-04"},
        {"Контролировать ограждение объекта", "MT-05"},
        {"Найти потерявшегося туриста", "MT-06"},
        {"Выявить очаг возгорания", "MT-07"},
        {"Подсчет животных", "MT-08"},
        {"Оценить состояние всходов", "MT-09"},
        {"Перевезти лекарства", "MT-10"},
        {"Обеспечить радиосвязь", "MT-11"},
        {"Снять рекламный ролик", "MT-12"},
        {"Отследить неизвестный дрон", "MT-13"}
    };
    for (const auto &testCase : intentCases) {
        const auto result = resolver.resolve(QString::fromUtf8(testCase.text));
        ok &= check(containsTemplate(result, QString::fromLatin1(testCase.id)) && result.value(QStringLiteral("recommendations")).toList().size() == 1 && !result.value(QStringLiteral("needsClarification")).toBool(), testCase.text);
    }

    const QVariantMap buildingInspection = resolver.resolve(QString::fromUtf8("необходим осмотр здания на предмет дефектов и проведение его обследования"));
    ok &= check(containsTemplate(buildingInspection, QStringLiteral("MT-03")) && !buildingInspection.value(QStringLiteral("needsClarification")).toBool() && buildingInspection.value(QStringLiteral("recommendations")).toList().size() == 1, "building defect inspection must resolve uniquely to MT-03");

    for (const auto &task : {QStringLiteral("проверка магистрали автодороги"),
                             QStringLiteral("обследовать железнодорожный путь"),
                             QStringLiteral("диагностика газопровода")}) {
        const auto result = resolver.resolve(task);
        ok &= check(containsTemplate(result, QStringLiteral("MT-03")) &&
                    result.value(QStringLiteral("recommendations")).toList().size() == 1 &&
                    !result.value(QStringLiteral("intentFacts")).toList().isEmpty(),
                    "infrastructure ontology must classify inspection");
    }
    const auto compoundOntology = resolver.resolve(QStringLiteral("Проверить автодорогу, затем доставить лекарства"));
    ok &= check(containsTemplate(compoundOntology, QStringLiteral("MT-03")) &&
                containsTemplate(compoundOntology, QStringLiteral("MT-10")) &&
                compoundOntology.value(QStringLiteral("recommendations")).toList().size() == 2,
                "separate clauses must preserve both mission objectives");

    const auto observation = resolver.resolve(QString::fromUtf8("наблюдение за объектом"));
    ok &= check(observation.value(QStringLiteral("needsClarification")).toBool() &&
                observation.value(QStringLiteral("recommendations")).toList().isEmpty() &&
                observation.value(QStringLiteral("alternatives")).toList().size() == 3 &&
                observation.value(QStringLiteral("clarificationPrompt")).toString().contains(QStringLiteral("техническое состояние")),
                "ambiguous observation must offer contextual alternatives without auto-selection");

    const QVariantMap empty = resolver.resolve(QString());
    ok &= check(empty.value(QStringLiteral("recommendations")).toList().isEmpty(),
                "empty input must not recommend a template");
    ok &= check(empty.value(QStringLiteral("needsClarification")).toBool(),
                "empty input must request clarification");

    const QVariantMap unknown = resolver.resolve(QStringLiteral("Сделать что-нибудь"));
    ok &= check(unknown.value(QStringLiteral("recommendations")).toList().isEmpty(),
                "unknown input must not recommend a template");
    ok &= check(unknown.value(QStringLiteral("needsClarification")).toBool(),
                "unknown input must request clarification");

    const QVariantMap multi =
        resolver.resolve(QStringLiteral("Сделать картографирование и 3D-модель"));
    ok &= check(containsTemplate(multi, QStringLiteral("MT-01")) &&
                containsTemplate(multi, QStringLiteral("MT-02")),
                "compound task must recommend both mapping and 3D reconstruction");

    const QVariantMap negated =
        resolver.resolve(QStringLiteral("Не нужно обнаруживать чужие БПЛА, требуется картографирование территории"));
    ok &= check(!containsTemplate(negated, QStringLiteral("MT-13")),
                "negated C-UAS request must not recommend MT-13");
    ok &= check(containsTemplate(negated, QStringLiteral("MT-01")),
                "positive mapping request must remain recommended beside a negated C-UAS phrase");

    const QVariantMap positiveAfterNegation =
        resolver.resolve(QStringLiteral("Не нужно обнаруживать чужие БПЛА, но требуется обнаружение чужих БПЛА"));
    ok &= check(containsTemplate(positiveAfterNegation, QStringLiteral("MT-13")),
                "a separate positive occurrence must not be suppressed by an earlier negation");

    const QVariantMap genericMention =
        resolver.resolve(QStringLiteral("Картографирование территории рядом с площадкой, где могут находиться БПЛА"));
    ok &= check(!containsTemplate(genericMention, QStringLiteral("MT-13")),
                "a generic mention of UAVs must not trigger C-UAS");

    // Task-intake composition: preserve intent, reject negation and distinguish
    // an alternative from an AND-combined task. Never promote a proposal to flight release.
    auto hasAlternative=[](const QVariantMap& result,const QString &id){
        for (const auto &entry:result.value(QStringLiteral("alternatives")).toList())
            if (entry.toMap().value(QStringLiteral("templateId")).toString()==id) return true;
        return false;
    };
    auto moduleIds=[](const QVariantMap &advice){
        QSet<QString> ids;
        for(const auto &entry:advice.value(QStringLiteral("modules")).toList())
            ids.insert(entry.toMap().value(QStringLiteral("moduleId")).toString());
        return ids;
    };
    const auto lineInspection=resolver.resolve(QStringLiteral(
        "проверить обрыв проводов на линии\nсделать снимки повреждений на участках"));
    ok &= check(containsTemplate(lineInspection,QStringLiteral("MT-03")) &&
        lineInspection.value(QStringLiteral("recommendations")).toList().size()==1 &&
        lineInspection.value(QStringLiteral("alternatives")).toList().isEmpty(),
        "line damage inspection: MT-03, no gratuitous mapping or media template");
    const auto lineAdvice=lineInspection.value(QStringLiteral("moduleAdvice")).toMap();
    const QSet<QString> expectedLine{QStringLiteral("TM-04"),QStringLiteral("TM-08"),QStringLiteral("TM-10"),
        QStringLiteral("TM-12"),QStringLiteral("TM-14")};
    ok &= check(moduleIds(lineAdvice)==expectedLine &&
        lineAdvice.value(QStringLiteral("modules")).toList().size()==expectedLine.size(),
        "line inspection modules: corridor, detail, product, energy, equipment; no duplicate");
    ok &= check(!lineAdvice.value(QStringLiteral("flightReleaseEligible")).toBool() &&
        lineAdvice.value(QStringLiteral("compatibilityStatus")).toString()==QStringLiteral("PENDING_VEHICLE_PAYLOAD_AND_CONSTRAINT_VALIDATION"),
        "module advice is not a compatibility or flight release decision");
    const auto mix=resolver.resolve(QStringLiteral(
        "Картографирование территории и проверить обрыв проводов на линии"));
    ok &= check(containsTemplate(mix,QStringLiteral("MT-01")) &&
        containsTemplate(mix,QStringLiteral("MT-03")) &&
        mix.value(QStringLiteral("recommendations")).toList().size()==2,
        "combined mapping and inspection must preserve both objectives");
    const auto mixWithNeural=resolver.resolve(QStringLiteral(
        "Картографирование территории и найти заблудившихся альпинистов"));
    ok &= check(containsTemplate(mixWithNeural,QStringLiteral("MT-01")) &&
        hasAlternative(mixWithNeural,QStringLiteral("MT-06")) &&
        mixWithNeural.value(QStringLiteral("needsClarification")).toBool(),
        "neural suggestion in a second clause not silently discarded");
    const auto choice=resolver.resolve(QStringLiteral("Картографирование территории или доставка медикаментов"));
    ok &= check(choice.value(QStringLiteral("recommendations")).toList().isEmpty() &&
        hasAlternative(choice,QStringLiteral("MT-01")) && hasAlternative(choice,QStringLiteral("MT-10")) &&
        choice.value(QStringLiteral("needsClarification")).toBool(),
        "OR must not automatically combine both tasks");
    const auto scopedNegative=resolver.resolve(QStringLiteral("Не требуется выполнять поиск пропавшего человека"));
    ok &= check(scopedNegative.value(QStringLiteral("recommendations")).toList().isEmpty() &&
        scopedNegative.value(QStringLiteral("alternatives")).toList().isEmpty(),
        "negative scope preceding an auxiliary verb");
    const auto joinedNegative=resolver.resolve(QStringLiteral(
        "Не нужно искать людей и обнаруживать чужие БПЛА, требуется картографирование территории"));
    ok &= check(joinedNegative.value(QStringLiteral("recommendations")).toList().size()==1 &&
        containsTemplate(joinedNegative,QStringLiteral("MT-01")) &&
        joinedNegative.value(QStringLiteral("alternatives")).toList().isEmpty(),
        "negative scope propagates across conjunction, independently affirmative clause retained");
    const auto manual=resolver.moduleAdvice(QStringLiteral(
        "Картографирование территории и проверить обрыв проводов на линии"),{QStringLiteral("MT-01")});
    ok &= check(moduleIds(manual).contains(QStringLiteral("TM-03")) &&
        !moduleIds(manual).contains(QStringLiteral("TM-04")) &&
        !moduleIds(manual).contains(QStringLiteral("TM-08")),
        "manually rejected inspection cannot contribute corridor/detail requirements");
    const auto multiUav=resolver.moduleAdvice(QStringLiteral("Картографирование территории, два БПЛА"),
        {QStringLiteral("MT-01")});
    ok &= check(multiUav.value(QStringLiteral("compatibilityStatus")).toString()==QStringLiteral("MULTI_UAV_NOT_ADMITTED") &&
        moduleIds(multiUav).contains(QStringLiteral("TM-13")) &&
        !multiUav.value(QStringLiteral("flightReleaseEligible")).toBool(),
        "explicit multi-UAV request surfaced without enabling multi-UAV");
    const auto multiIntake=resolver.resolve(QStringLiteral("Картографирование территории, два БПЛА"));
    ok &= check(containsTemplate(multiIntake,QStringLiteral("MT-01")) &&
        !containsTemplate(multiIntake,QStringLiteral("MT-13")) &&
        !hasAlternative(multiIntake,QStringLiteral("MT-13")) &&
        multiIntake.value(QStringLiteral("moduleAdvice")).toMap().value(QStringLiteral("compatibilityStatus")).toString()==QStringLiteral("MULTI_UAV_NOT_ADMITTED"),
        "fleet count is a blocked requirement, not detection of foreign aircraft");
    const auto tooLong=resolver.resolve(QString(8193,QLatin1Char('a')));
    ok &= check(tooLong.value(QStringLiteral("recommendations")).toList().isEmpty() &&
        tooLong.value(QStringLiteral("moduleAdvice")).toMap().value(QStringLiteral("compatibilityStatus")).toString()==QStringLiteral("INPUT_REQUIRES_REVIEW"),
        "oversized task must be reviewed rather than partially interpreted");
    ok &= check(moduleIds(resolver.moduleAdvice(QStringLiteral(""),{})).isEmpty(),
        "no assigned template, no independent module plan");

    return ok ? 0 : 1;
}
