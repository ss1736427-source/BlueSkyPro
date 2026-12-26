#include "MissionTemplateResolver.h"

#include <QCoreApplication>
#include <QVariantList>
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

    return ok ? 0 : 1;
}
