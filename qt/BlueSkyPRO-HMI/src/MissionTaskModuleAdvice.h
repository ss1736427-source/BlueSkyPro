#pragma once

#include <algorithm>
#include <array>
#include <cstddef>
#include <set>
#include <vector>

namespace MissionTaskModuleAdvice {
// Advisory requirements, not a planner or capability validator. IDs are from
// TASK_MODULES_ARCHITECTURE.md; no extra MT templates are introduced.
inline constexpr int version = 1;
enum class Fact {
    Area, Corridor, PointRoute, MandatoryPoint, AroundObject, Surface,
    Transect, Detail, Product, Deadline, Repeat, Reacquire, MultiUav
};
struct Module {
    int id;
    const char *name;
    const char *reason;
    const char *phase;
};
inline constexpr std::array<Module,16> registry{{
    {1, "Маршрут по точкам", "Соединить заданные точки/площадки.", "GEOMETRY"},
    {2, "Обязательные точки", "Сохранить явно заданные точки прохождения.", "GEOMETRY"},
    {3, "Покрытие площади", "Обеспечить сбор данных по заданной площади.", "GEOMETRY"},
    {4, "Покрытие коридора", "Обследовать линейный объект по заданной геометрии.", "GEOMETRY"},
    {5, "Обзор вокруг объекта", "Получить требуемые ракурсы объекта.", "ACQUISITION"},
    {6, "Съёмка поверхности", "Определить условия съёмки заданной поверхности.", "ACQUISITION"},
    {7, "Профиль / трансекта", "Получить данные по заданному профилю.", "GEOMETRY"},
    {8, "Детальная съёмка цели", "Зафиксировать состояние или найденные детали.", "ACQUISITION"},
    {9, "Поиск", "Найти требуемый объект или явление.", "ACQUISITION"},
    {10, "Сбор данных / продукт", "Определить требуемые снимки, измерения или результат.", "OUTPUT"},
    {11, "Время / срок", "Учесть явно заданный срок или интервал.", "CONSTRAINT"},
    {12, "Энергия / резерв", "Проверить расчётную энергию и обязательный резерв.", "CONSTRAINT"},
    {13, "Распределение между БПЛА", "Требуется отдельное подтверждение поддержки нескольких БПЛА.", "CONSTRAINT"},
    {14, "БПЛА / оборудование", "Проверить пригодность БПЛА и сенсоров под результат.", "CONSTRAINT"},
    {15, "Повторный мониторинг", "Сопоставить повторные наблюдения.", "ACQUISITION"},
    {16, "Повторный сбор данных", "Проверить необходимость восстановления неполного результата.", "OUTPUT"}
}};
struct Entry {
    int id;
    std::set<int> templateIds;
    std::set<Fact> facts;
    bool systemDerived = false;
};
struct Advice {
    std::vector<Entry> modules;
    bool multipleAircraftRequested = false;
};
inline const Module &definition(int id) { return registry.at(static_cast<std::size_t>(id-1)); }

inline Advice recommend(const std::vector<int> &templates, const std::set<Fact> &facts)
{
    Advice result;
    std::set<int> valid;
    for (const auto id : templates) if (id >= 1 && id <= 13) valid.insert(id);
    if (valid.empty()) return result;
    auto entry = [&](int id) -> Entry& {
        auto it = std::find_if(result.modules.begin(),result.modules.end(),[&](const Entry &e){return e.id==id;});
        if (it == result.modules.end()) {
            result.modules.push_back(Entry{id,{}, {},false});
            return result.modules.back();
        }
        return *it;
    };
    auto add = [&](int id, int mt) { entry(id).templateIds.insert(mt); };
    // Conservative mapping: geometry for a named object is not assumed to be
    // an area/orbit/vertical surface; explicit geometry facts add that module.
    for (const int mt : valid) {
        switch (mt) {
        case 1: add(3,mt); add(10,mt); break;
        case 2: add(10,mt); break;
        case 3: add(8,mt); add(10,mt); break;
        case 4: add(15,mt); add(10,mt); break;
        case 5: add(10,mt); break;
        case 6: add(9,mt); add(8,mt); break;
        case 7: add(10,mt); break;
        case 8: add(10,mt); break;
        case 9: add(3,mt); add(10,mt); break;
        case 10: add(1,mt); break;
        case 11: break; // no route or orbit inferred solely from relay intent
        case 12: add(10,mt); break;
        case 13: add(9,mt); break;
        }
        add(12,mt);
        add(14,mt);
    }
    for (const auto fact : facts) {
        int id=0;
        switch (fact) {
        case Fact::Area: id=3; break;
        case Fact::Corridor: id=4; break;
        case Fact::PointRoute: id=1; break;
        case Fact::MandatoryPoint: id=2; break;
        case Fact::AroundObject: id=5; break;
        case Fact::Surface: id=6; break;
        case Fact::Transect: id=7; break;
        case Fact::Detail: id=8; break;
        case Fact::Product: id=10; break;
        case Fact::Deadline: id=11; break;
        case Fact::Repeat: id=15; break;
        case Fact::Reacquire: id=16; break;
        case Fact::MultiUav: id=13; result.multipleAircraftRequested=true; break;
        }
        if (id) { auto &e=entry(id); e.facts.insert(fact); e.systemDerived=true; }
    }
    // Stable display order: these are requirements, NOT a flight action sequence.
    std::sort(result.modules.begin(),result.modules.end(),[](const Entry &a,const Entry &b){return a.id<b.id;});
    return result;
}
}
