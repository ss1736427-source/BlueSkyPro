.pragma library

// Canonical reference-only UAV catalogue consumed by Administrator and Flight Planning.
// Manufacturer maxima are source-qualified reference values, never operational limits.
var schemaVersion = "UAV-REFERENCE-CATALOG-001";
var dataStatus = "REFERENCE_ONLY";

// Manufacturer registry. Country identifies manufacturer origin, not component sourcing.
var manufacturers = [
    { id:"MANUFACTURER-GEOSCAN", name:"ГК «Геоскан»", country:"RU", source:"https://www.geoscan.ru/ru/products" },
    { id:"MANUFACTURER-SUPERCAM", name:"ГК «Беспилотные системы» (Supercam)", country:"RU", source:"https://supercam.aero/catalog/" },
    { id:"MANUFACTURER-ALBATROS", name:"ООО «Альбатрос»", country:"RU", source:"https://alb-aero.ru/catalog/bpla-samoletnogo-tipa/albatros-m5/" }
];
var catalogRevision = "2026-11-15-RU-001";

var types = [
    { id:"UAV-TYPE-001", name:"Мультикоптер", nameEn:"Multirotor", family:"MULTIROTOR", description:"Вертикальный взлёт и посадка, зависание, точное позиционирование и работа на малых скоростях.", capabilityIds:["CAP-001","CAP-002","CAP-003","CAP-004","CAP-005","CAP-006","CAP-007","CAP-008","CAP-012","CAP-013","CAP-014","CAP-015","CAP-018","CAP-019","CAP-020"], capabilities:["VTOL","HOVER","LOW_SPEED_MANEUVER","PRECISE_POSITIONING","MAPPING","INSPECTION"], planningNotes:"Проверять запас энергии на зависание, ветровую нагрузку и подтверждённую динамику горизонтального манёвра." },
    { id:"UAV-TYPE-002", name:"Самолётный тип", nameEn:"Fixed-Wing", family:"FIXED_WING", description:"Крылатая схема для длительного и эффективного полёта по маршруту; зависание не предусмотрено.", capabilityIds:["CAP-001","CAP-002","CAP-003","CAP-004","CAP-005","CAP-006","CAP-011","CAP-012","CAP-013","CAP-014","CAP-016","CAP-018","CAP-019","CAP-020"], capabilities:["LONG_RANGE","LONG_ENDURANCE","AREA_COVERAGE","CRUISE_FLIGHT"], planningNotes:"Требуются подтверждённые скорость сваливания, допустимые крен и перегрузка, радиус разворота и параметры взлёта/посадки." },
    { id:"UAV-TYPE-003", name:"VTOL", nameEn:"VTOL", family:"VTOL", description:"Вертикальный взлёт/посадка с переходом в самолётный режим для маршрутного полёта.", capabilityIds:["CAP-001","CAP-002","CAP-003","CAP-004","CAP-005","CAP-006","CAP-007","CAP-008","CAP-009","CAP-011","CAP-012","CAP-013","CAP-014","CAP-016","CAP-018","CAP-019","CAP-020"], capabilities:["VERTICAL_TAKEOFF","TRANSITION","CRUISE_FLIGHT","LONG_RANGE","AREA_COVERAGE"], planningNotes:"Отдельно проверять переходные режимы, ограничения ветра и энергии вертикальных фаз." },
    { id:"UAV-TYPE-004", name:"HALE", nameEn:"HALE", family:"HALE", description:"Высотная платформа большой продолжительности полёта.", capabilityIds:["CAP-001","CAP-002","CAP-011","CAP-015","CAP-018"], capabilities:["HIGH_ALTITUDE","LONG_ENDURANCE","WIDE_AREA_SURVEILLANCE"], planningNotes:"Нужны высотные ограничения, температурная/атмосферная модель и подтверждённая энергетика на эшелоне." },
    { id:"UAV-TYPE-005", name:"Грузовой БПЛА", nameEn:"Cargo UAV", family:"CARGO", description:"Платформа для перевозки и доставки полезной нагрузки.", capabilityIds:["CAP-001","CAP-009","CAP-019","CAP-020"], capabilities:["CARGO_TRANSPORT","PAYLOAD_MASS","DELIVERY"], planningNotes:"Проверять массу, центр тяжести, крепление груза, режимы сброса/выгрузки и энергетический резерв." },
    { id:"UAV-TYPE-006", name:"Drone-in-a-Box", nameEn:"Drone-in-a-Box", family:"DIB", description:"Беспилотная платформа с автоматизированной док-станцией, зарядкой и повторяемыми вылетами.", capabilityIds:["CAP-001","CAP-002","CAP-003","CAP-004","CAP-007","CAP-008","CAP-010","CAP-013","CAP-019","CAP-020"], capabilities:["AUTOMATED_LAUNCH","DOCKING","CHARGING","REMOTE_OPERATIONS","REPEATED_MISSIONS"], planningNotes:"Требуются совместимость с доком, точность автоматической посадки, состояние зарядки и регламент обслуживания." },
    { id:"UAV-TYPE-007", name:"Ретранслятор", nameEn:"Relay UAV", family:"RELAY", description:"Платформа для воздушного узла связи и расширения зоны C2/телеметрии.", capabilityIds:["CAP-001","CAP-002","CAP-015","CAP-018","CAP-019"], capabilities:["AIRBORNE_RELAY","C2_EXTENSION","COMMUNICATIONS_PAYLOAD"], planningNotes:"Проверять радиолинию, радиогоризонт, частоты, энергопотребление оборудования и устойчивость позиции." },
    { id:"UAV-TYPE-008", name:"Инспекционный БПЛА", nameEn:"Inspection UAV", family:"INSPECTION", description:"Платформа для осмотра инфраструктуры и объектов с профильными датчиками.", capabilityIds:["CAP-001","CAP-002","CAP-004","CAP-006","CAP-014","CAP-018","CAP-019","CAP-020"], capabilities:["INSPECTION","CLOSE_RANGE_OPERATIONS","SENSOR_PAYLOAD","PRECISE_POSITIONING"], planningNotes:"Учитывать безопасные дистанции, точность навигации, поле зрения датчиков и требования к сбору данных." },
    { id:"UAV-TYPE-009", name:"Поисково-спасательный БПЛА", nameEn:"Search and Rescue UAV", family:"SAR", description:"Платформа поиска и спасения с возможной тепловизионной, осветительной и звуковой нагрузкой.", capabilityIds:["CAP-001","CAP-002","CAP-007","CAP-008","CAP-013","CAP-018","CAP-019","CAP-020"], capabilities:["SEARCH","THERMAL_IMAGING","SPOTLIGHT","LOUDSPEAKER","EMERGENCY_OPERATIONS"], planningNotes:"Проверять приоритет покрытия, доступность каналов связи, время на районе и резерв для возвращения." },
    { id:"UAV-TYPE-010", name:"Многоцелевая платформа", nameEn:"Multi-Mission UAV", family:"MULTI_MISSION", description:"Платформа для нескольких классов задач с управляемыми вариантами полезной нагрузки и конфигурации.", capabilityIds:["CAP-001","CAP-002","CAP-003","CAP-004","CAP-005","CAP-006","CAP-007","CAP-011","CAP-012","CAP-013","CAP-014","CAP-018","CAP-019","CAP-020"], capabilities:["MAPPING","INSPECTION","SURVEILLANCE","PAYLOAD_VARIANTS","MULTI_MISSION"], planningNotes:"Каждая комбинация оборудования должна иметь отдельную ревизию и проверку совместимости." }
];

var models = [
    { id:"DJI-M350-RTK", manufacturer:"DJI", model:"Matrice 350 RTK", typeId:"UAV-TYPE-001", category:"Промышленный мультикоптер", mtowKg:9.2, massKg:3.77, massWithBatteryKg:6.47, maxSpeedMps:23, maxFlightTimeMin:55, maxWindMps:12, ip:"IP55", temperature:"−20…+50 °C", gnss:"GPS, GLONASS, BeiDou, Galileo", rtk:"1 cm + 1 ppm H / 1.5 cm + 1 ppm V", battery:"2 × TB65 или 2 × TB60; смешивание запрещено", payload:"Поддерживаемые DJI Zenmuse и сертифицированные Payload SDK", source:"https://www.dji.com/support/product/matrice-350-rtk", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","operationalBankLimit","validatedEnergyModel"], note:"Максимальная скорость/ветер/время — опубликованные максимумы, не плановые пределы." },
    { id:"DJI-M300-RTK", manufacturer:"DJI", model:"Matrice 300 RTK", typeId:"UAV-TYPE-001", category:"Промышленный мультикоптер", mtowKg:9.0, massKg:3.6, massWithBatteryKg:6.3, maxSpeedMps:23, maxFlightTimeMin:55, maxWindMps:12, ip:"IP45", temperature:"−20…+50 °C", gnss:"GPS, GLONASS, BeiDou, Galileo", battery:"TB60; TB50/TB55 не поддерживаются", payload:"Поддерживаемые DJI Zenmuse; схема подвеса зависит от конфигурации", source:"https://www.dji.com/support/product/matrice-300", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","operationalBankLimit","validatedEnergyModel"], note:"Максимальные характеристики производителя не являются эксплуатационными лимитами." },
    { id:"DJI-M30", manufacturer:"DJI", model:"Matrice 30", typeId:"UAV-TYPE-001", category:"Промышленный мультикоптер, интегрированные датчики", mtowKg:4.069, massWithBatteryKg:3.77, maxSpeedMps:23, maxFlightTimeMin:41, maxHoverTimeMin:36, maxWindMps:12, ip:"IP55", temperature:"−20…+50 °C", gnss:"GPS, Galileo, BeiDou; GLONASS с RTK-модулем", battery:"2 × TB30", payload:"Интегрированная камера широкого/зум-диапазона и лазерный дальномер", source:"https://www.dji.com/support/product/matrice-30", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Не считать универсальной платформой для внешних подвесов." },
    { id:"DJI-M30T", manufacturer:"DJI", model:"Matrice 30T", typeId:"UAV-TYPE-001", category:"Промышленный мультикоптер, тепловизионная версия", mtowKg:4.069, massWithBatteryKg:3.77, maxSpeedMps:23, maxFlightTimeMin:41, maxHoverTimeMin:36, maxWindMps:12, ip:"IP55", temperature:"−20…+50 °C", gnss:"GPS, Galileo, BeiDou; GLONASS с RTK-модулем", battery:"2 × TB30", payload:"Интегрированные широкоугольная, зум-, тепловизионная камеры и лазерный дальномер", source:"https://www.dji.com/support/product/matrice-30", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Датчики являются частью варианта модели." },
    { id:"DJI-M4E", manufacturer:"DJI", model:"Matrice 4E", typeId:"UAV-TYPE-001", category:"Компактный промышленный мультикоптер для картографии", mtowKg:1.42, massKg:1.219, maxSpeedMps:21, maxFlightTimeMin:49, maxHoverTimeMin:42, maxWindMps:12, temperature:"−10…+40 °C", gnss:"GPS, Galileo, BeiDou, GLONASS с RTK-модулем", battery:"Matrice 4 Series Intelligent Flight Battery", payload:"Интегрированные широкоугольная, средняя теле- и телекамеры; механический затвор", source:"https://enterprise.dji.com/matrice-4-series/specs", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Ветровое сопротивление 12 м/с указано производителем для взлёта/посадки." },
    { id:"DJI-M4T", manufacturer:"DJI", model:"Matrice 4T", typeId:"UAV-TYPE-001", category:"Компактный промышленный мультикоптер для инспекции/поиска", mtowKg:1.42, massKg:1.219, maxSpeedMps:21, maxFlightTimeMin:49, maxHoverTimeMin:42, maxWindMps:12, temperature:"−10…+40 °C", gnss:"GPS, Galileo, BeiDou, GLONASS с RTK-модулем", battery:"Matrice 4 Series Intelligent Flight Battery", payload:"Интегрированные широкоугольная, теле-, тепловизионная камеры и лазерный дальномер", source:"https://enterprise.dji.com/matrice-4-series/specs", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Ветровое сопротивление 12 м/с указано производителем для взлёта/посадки." },
    { id:"DJI-MAVIC-3E", manufacturer:"DJI", model:"Mavic 3 Enterprise", typeId:"UAV-TYPE-001", category:"Компактный картографический мультикоптер", mtowKg:1.05, massKg:0.915, maxSpeedMps:15, maxFlightTimeMin:45, maxWindMps:12, temperature:"−10…+40 °C", gnss:"GPS, Galileo, BeiDou; GLONASS с RTK-модулем", battery:"Mavic 3 Enterprise Series Battery; EU C1 вариант отдельный", payload:"Интегрированная широкоугольная камера; механический затвор; опциональный RTK-модуль", source:"https://enterprise.dji.com/mavic-3-enterprise/specs", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","brakingEnvelope","validatedEnergyModel"], note:"12 м/с ветра относится к взлёту/посадке. Время 45 мин — тест без ветра до 0% батареи." },
    { id:"DJI-MAVIC-4-PRO", manufacturer:"DJI", model:"Mavic 4 Pro", typeId:"UAV-TYPE-001", category:"Потребительский мультикоптер с камерной системой", massKg:1.063, maxSpeedMps:25, maxFlightTimeMin:51, maxHoverTimeMin:45, maxWindMps:12, temperature:"−10…+40 °C", gnss:"GPS, Galileo, BeiDou", payload:"Интегрированная многокамерная система", source:"https://www.dji.com/mavic-4-pro/specs", qualification:"OFFICIAL_SPEC", unknowns:["configurationSpecificMtow","minimumTurnRadius","sustainedLateralAcceleration","validatedMappingCameraModel","validatedEnergyModel"], note:"Не считать автоматически квалифицированной картографической платформой." },
    { id:"DJI-AIR-3S", manufacturer:"DJI", model:"Air 3S", typeId:"UAV-TYPE-001", category:"Потребительский мультикоптер с камерной системой", massKg:0.724, maxSpeedMps:21, maxFlightTimeMin:45, maxHoverTimeMin:41, maxWindMps:12, temperature:"−10…+40 °C", gnss:"GPS, Galileo, BeiDou", payload:"Интегрированная широкоугольная и средняя теле-камера", source:"https://www.dji.com/air-3s/specs", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","validatedMappingCameraModel","validatedEnergyModel"], note:"Максимум 21 м/с указан для Sport без ветра; EU региональное ограничение отдельно." },
    { id:"DJI-MINI-4-PRO", manufacturer:"DJI", model:"Mini 4 Pro", typeId:"UAV-TYPE-001", category:"Компактный мультикоптер", massKg:null, maxSpeedMps:16, maxFlightTimeMin:34, maxWindMps:10.7, temperature:"−10…+40 °C", gnss:"GPS, Galileo, BeiDou", battery:"Стандартная батарея или Battery Plus — разные конфигурации", payload:"Интегрированная камера; внешняя полезная нагрузка не предполагается", source:"https://www.dji.com/mini-4-pro/specs", qualification:"OFFICIAL_SPEC", unknowns:["exactMassByBatteryConfiguration","minimumTurnRadius","sustainedLateralAcceleration","validatedMappingCameraModel","validatedEnergyModel"], note:"Стандартная масса менее 249 г; Battery Plus меняет массу и время полёта." },
    { id:"DJI-M30D", manufacturer:"DJI", model:"Matrice 3D", typeId:"UAV-TYPE-006", category:"Автоматизированная платформа DJI Dock 2", ip:"IP54", payload:"Интегрированная широкоугольная камера 4/3 CMOS 20 MP и телеобъектив; без тепловизора", source:"https://enterprise.dji.com/dock-2", qualification:"OFFICIAL_SPEC", unknowns:["mtow","maxSpeed","maxFlightTime","minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Платформа связана производителем с DJI Dock 2; не считать внешние подвесы совместимыми." },
    { id:"DJI-M30TD", manufacturer:"DJI", model:"Matrice 3TD", typeId:"UAV-TYPE-006", category:"Автоматизированная платформа DJI Dock 2, тепловизионная", ip:"IP54", payload:"Интегрированные широкоугольная 1/1.32-inch 48 MP, теле- и тепловизионная камеры", source:"https://enterprise.dji.com/dock-2", qualification:"OFFICIAL_SPEC", unknowns:["mtow","maxSpeed","maxFlightTime","minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Платформа связана производителем с DJI Dock 2; датчики интегрированы." },
    { id:"DJI-MAVIC-3T", manufacturer:"DJI", model:"Mavic 3 Thermal", typeId:"UAV-TYPE-001", category:"Компактный промышленный мультикоптер, тепловизионный", massKg:0.920, maxSpeedMps:15, maxFlightTimeMin:45, maxWindMps:12, temperature:"−10…+40 °C", gnss:"GPS, Galileo, BeiDou; GLONASS с RTK-модулем", battery:"Mavic 3 Enterprise Series Battery; EU C1 конфигурации учитывать отдельно", payload:"Интегрированные широкоугольная, теле- и тепловизионная камеры", source:"https://enterprise.dji.com/mavic-3-enterprise/specs", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","brakingEnvelope","validatedEnergyModel"], note:"Сенсорная конфигурация фиксированная; не смешивать с Mavic 3E и Mavic 3TA." },
    { id:"AUTEL-EVO-MAX-4T", manufacturer:"Autel Robotics", model:"EVO Max 4T", typeId:"UAV-TYPE-001", category:"Промышленный мультикоптер, интегрированная сенсорная система", mtowKg:1.999, massKg:1.645, maxSpeedMps:23, maxFlightTimeMin:42, maxHoverTimeMin:38, maxWindMps:12, ip:"IP43", gnss:"GPS, GLONASS, Galileo, BeiDou", battery:"ABX40 / ABX41 — условия конфигурации и высоты различаются", payload:"Интегрированная Fusion 4T", source:"https://autelrobotics.com/productdetail/evo-max-4t.html", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Масса указана с ABX40, Fusion 4T и пропеллерами; региональные MTOW отличаются." },
    { id:"WINGTRAONE-GEN2", manufacturer:"Wingtra", model:"WingtraOne GEN II", typeId:"UAV-TYPE-003", category:"VTOL с самолётным крейсерским режимом", maxSpeedMps:16, cruiseSpeedMps:16, sustainedWindMps:12, gustWindMps:18, groundWindLimitMps:8, mtowKg:null, source:"https://wingtra.com/wingtraone-gen-ii-drone/", qualification:"OFFICIAL_SPEC", unknowns:["mtowVariantResolution","minimumTurnRadius","operationalBankLimit","transitionEnvelope","validatedEnergyModel"], note:"В документах есть расхождение MTOW 4.5/4.8 кг; не использовать до подтверждения варианта. 8 м/с — наземный лимит устойчивого ветра." },
    { id:"TRINITY-PRO", manufacturer:"Quantum-Systems", model:"Trinity Pro", typeId:"UAV-TYPE-003", category:"VTOL с самолётным крейсерским режимом", cruiseSpeedMps:17, hoverWindToleranceMps:11, cruiseWindToleranceMps:14, source:"https://quantum-systems.com/us/trinity-pro/", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","operationalBankLimit","transitionEnvelope","validatedEnergyModel"], note:"Ветер зависит от фазы; руководство может задавать более низкие ограничения, чем рекламный максимум." },
    // Russian civil/industrial platforms. All values remain manufacturer reference data.
    { id:"GEOSCAN-201-GEO", manufacturer:"ГК «Геоскан»", manufacturerCountry:"RU", model:"Геоскан 201 Геодезия", typeId:"UAV-TYPE-002", category:"Самолётный БВС для аэросъёмки", maxFlightTimeMin:180, source:"https://www.geoscan.ru/ru/products/geoscan201/geo", qualification:"OFFICIAL_SPEC", unknowns:["mtow","payloadMass","cruiseSpeed","maxSpeed","windLimit","minimumTurnRadius","operationalBankLimit","validatedEnergyModel"], note:"Время до 3 ч опубликовано производителем. Не переносить параметры других модификаций Геоскан 201 на эту конфигурацию." },
    { id:"GEOSCAN-401-GEO", manufacturer:"ГК «Геоскан»", manufacturerCountry:"RU", model:"Геоскан 401 Геодезия", typeId:"UAV-TYPE-001", category:"Мультироторный БВС с вертикальным взлётом и посадкой", mtowKg:9.3, maxFlightTimeMin:60, maxSpeedMps:10, maxWindMps:12, maxAltitudeAglM:500, maxPayloadKg:2.5, temperature:"−20…+40 °C", source:"https://www.geoscan.ru/ru/products/geoscan401/geo", qualification:"OFFICIAL_SPEC", unknowns:["minimumTurnRadius","sustainedLateralAcceleration","operationalBankLimit","validatedEnergyModel"], note:"Значения относятся к версии Геоскан 401 Геодезия. Не смешивать с Геоскан 401 Геофизика/Лидар и их полезными нагрузками." },
    { id:"GEOSCAN-701", manufacturer:"ГК «Геоскан»", manufacturerCountry:"RU", model:"Геоскан 701", typeId:"UAV-TYPE-002", category:"Самолётный БВС с ДВС, катапультный старт и парашютная посадка", mtowKg:22, maxPayloadKg:3.5, maxFlightTimeMin:600, cruiseSpeedMps:27.78, maxSpeedMps:33.33, maxAltitudeMslM:4500, temperature:"−20…+40 °C", source:"https://www.geoscan.ru/ru/products/geoscan701", qualification:"OFFICIAL_SPEC", unknowns:["windLimitByPhase","minimumTurnRadius","operationalBankLimit","fuelConsumptionModel","validatedEnergyModel"], note:"Максимальная длительность и скорость — опубликованные значения производителя. ДВС: для энергетики требуется отдельная топливная модель и конфигурация нагрузки." },
    { id:"GEOSCAN-801", manufacturer:"ГК «Геоскан»", manufacturerCountry:"RU", model:"Геоскан 801", typeId:"UAV-TYPE-001", category:"Мультироторный квадрокоптер для видеомониторинга", massKg:1.5, maxSpeedMps:15, maxFlightTimeMin:40, maxAltitudeMslM:4000, temperature:"−20…+40 °C", payload:"Интегрированные камеры видимого спектра и тепловизор 640×512; 3-осевой подвес", source:"https://www.geoscan.ru/ru/products/geoscan801", qualification:"OFFICIAL_SPEC", unknowns:["mtow","maxPayloadKg","windLimit","minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Масса 1,5 кг указана с АКБ и винтами. Камеры являются частью конфигурации модели." },
    { id:"GEOSCAN-GEMINI", manufacturer:"ГК «Геоскан»", manufacturerCountry:"RU", model:"Геоскан Gemini", typeId:"UAV-TYPE-001", category:"Мультироторный аэрофотосъёмочный комплекс", massKg:2.0, maxSpeedMps:15, maxFlightTimeMin:40, maxWindMps:10, maxAltitudeAglM:500, maxAltitudeMslM:4000, temperature:"−15…+40 °C", battery:"Li-ion 21,6 В, 6700 мА·ч, 144,7 Вт·ч", payload:"Фотокамера 24 Мп, объектив 20 мм, механический затвор", source:"https://www.geoscan.ru/ru/products/gemini", qualification:"OFFICIAL_SPEC", unknowns:["mtow","maxPayloadKg","minimumTurnRadius","sustainedLateralAcceleration","validatedEnergyModel"], note:"Скорость 54 км/ч преобразована в 15 м/с. Высоты AGL и AMSL — разные ограничения, хранить раздельно." },
    { id:"SUPERCAM-S150", manufacturer:"ГК «Беспилотные системы» (Supercam)", manufacturerCountry:"RU", model:"Supercam S150", typeId:"UAV-TYPE-002", category:"Самолётный БВС, катапультный старт", mtowKg:5.5, maxFlightTimeMin:90, maxSpeedMps:33.33, maxFlightRangeKm:110, wingspanM:1.5, source:"https://supercam.aero/catalog/supercams150", qualification:"OFFICIAL_SPEC", unknowns:["cruiseSpeed","windLimitByPhase","landingMethodDetails","minimumTurnRadius","operationalBankLimit","validatedEnergyModel"], note:"Скорость 65–120 км/ч и дальность не менее 110 км опубликованы производителем. Радиолиния не является дальностью безопасного маршрута." },
    { id:"SUPERCAM-S350", manufacturer:"ГК «Беспилотные системы» (Supercam)", manufacturerCountry:"RU", model:"Supercam S350", typeId:"UAV-TYPE-002", category:"Самолётный БВС, катапультный старт и парашютная посадка", maxFlightTimeMin:270, maxSpeedMps:33.33, maxFlightRangeKm:240, wingspanM:3.2, maxWindMps:15, minOperationalAltitudeM:150, maxOperationalAltitudeM:5000, temperature:"−40…+45 °C", source:"https://supercam.aero/catalog/supercam-s350", qualification:"OFFICIAL_SPEC", unknowns:["mtow","maxPayloadKg","cruiseSpeed","minimumTurnRadius","operationalBankLimit","validatedEnergyModel"], note:"MTOW намеренно UNKNOWN: русская страница указывает 15,5 кг, англоязычная — 11,5 кг. Требуется подтверждение точной модификации/ревизии." },
    { id:"SUPERCAM-SX350", manufacturer:"ГК «Беспилотные системы» (Supercam)", manufacturerCountry:"RU", model:"Supercam SX350", typeId:"UAV-TYPE-003", category:"VTOL-конвертоплан с вертикальным взлётом и посадкой", mtowKg:16, maxFlightTimeMin:120, maxSpeedMps:33.33, maxFlightRangeKm:160, wingspanM:3.2, maxWindMps:15, minOperationalAltitudeM:150, maxOperationalAltitudeM:5000, temperature:"−40…+45 °C", source:"https://supercam.aero/catalog/supercam-sx350", qualification:"OFFICIAL_SPEC", unknowns:["maxPayloadKg","transitionEnvelope","minimumTurnRadius","operationalBankLimit","validatedEnergyModel"], note:"Переходные режимы VTOL→крейсерский полёт и обратно требуют отдельной модели и подтверждённых ограничений." },
    { id:"ALBATROS-M5", manufacturer:"ООО «Альбатрос»", manufacturerCountry:"RU", model:"Альбатрос М5", typeId:"UAV-TYPE-002", category:"Самолётный БВС, катапультный старт и парашютная посадка", mtowKg:12, maxPayloadKg:3, cruiseSpeedMps:20, maxSpeedMps:33.33, maxWindMps:16, maxAltitudeMslM:5000, minOperationalAltitudeM:100, maxOperationalAltitudeM:5000, temperature:"−30…+50 °C", source:"https://www.alb.aero/catalog/bpla-samoletnogo-tipa/albatros-m5/", qualification:"OFFICIAL_SPEC", unknowns:["maxFlightTimeMin","maxFlightRangeKm","minimumTurnRadius","operationalBankLimit","validatedEnergyModel"], note:"У производителя есть расхождения: рекламное описание 4,5 ч/300 км против подробной таблицы до 4 ч/250 км. MTOW/нагрузка взяты из подробной таблицы 12/3 кг; время и дальность оставлены UNKNOWN до сверки актуального РЭ." }
];

function typeById(id) {
    for (var i=0;i<types.length;i++) if(types[i].id===id) return types[i];
    return null;
}
function modelById(id) {
    for (var i=0;i<models.length;i++) if(models[i].id===id) return models[i];
    return null;
}

// Standard battery, integrated wide camera. See UAV_CONFIGURATION_REFERENCE_CATALOG_001 §20.
// The virtual identity is stable across revisions, separate from a real aircraft ID.
function virtualMt01Reference(mode, templateIds) {
    if (mode !== "VIRTUAL" || !Array.isArray(templateIds)
            || templateIds.length !== 1 || templateIds[0] !== "MT-01")
        return null;
    var model = modelById("DJI-MAVIC-3E");
    if (!model || model.typeId !== "UAV-TYPE-001") return null;

    var vehicleId = "SIL-MAVIC-3E";
    var cameraId = model.id + "-WIDE";
    var vehicle = {
        vehicleId: vehicleId, recordOrigin: "SIL_FIXTURE",
        referenceModelId: model.id, referenceCatalogVersion: schemaVersion,
        configurationId: "MAVIC-3E-STANDARD", configurationType: "STANDARD",
        configurationVersion: "MAVIC-3E-STANDARD-REFERENCE-001",
        validationState: dataStatus, approvalState: "PENDING"
    };
    var camera = {
        vehicleId: vehicleId, recordOrigin: vehicle.recordOrigin,
        equipmentId: cameraId, equipmentClass: "CAMERA",
        equipmentProfileId: cameraId + "-PROFILE",
        configurationVersion: "MAVIC-3E-WIDE-REFERENCE-001",
        compatibilityState: "COMPATIBLE", verificationState: "NOT_VERIFIED",
        calibrationState: "NOT_VERIFIED"
    };
    return {
        vehicle: vehicle, camera: camera,
        // Manufacturer reference, standard battery, Normal mode; not operational approval.
        passport: {
            revision: "MAVIC-3E-STANDARD-PASSPORT-002",
            sourceReference: model.source, evidence: "MANUFACTURER_REFERENCE",
            motionClass: "MULTIROTOR", flightMode: "NORMAL",
            massKg: 0.915, maximumTakeoffMassKg: 1.05,
            maximumHorizontalSpeedMps: 15, maximumAscentSpeedMps: 6,
            maximumDescentSpeedMps: 6, maximumPitchDeg: 30,
            maximumAngularVelocityDegS: 200,
            maximumTakeoffLandingWindMps: 12, maximumTakeoffAltitudeAmslM: 6000,
            referenceFlightTimeMin: 45, referenceHoverTimeMin: 38,
            batteryEnergyWh: 77, batteryCapacityMah: 5000, batteryVoltageV: 15.4,
            minimumTemperatureC: -10, maximumTemperatureC: 40,
            minimumJpegIntervalS: 0.7, minimumJpegRawIntervalS: 3,
            cameraWidthPx: 5280, cameraHeightPx: 3956,
            unknowns: ["sustainedLateralAcceleration", "brakingEnvelope", "validatedEnergyModel", "operationalBankLimit"]
        },
        cameraParameters: {
            cameraConfigurationId: cameraId, imageWidthPx: 5280, imageHeightPx: 3956,
            // Nominal optical model and representative sandbox planning assumptions.
            // Not a measured calibration or operational flight authorization.
            focalLengthMm: 12.29, pixelPitchUm: 3.28,
            targetGsdCmPx: 2.5, forwardOverlapPercent: 80, sideOverlapPercent: 70,
            minimumAltitudeAglM: 30, maximumAltitudeAglM: 120,
            cruiseSpeedMps: 5, lineAngleDeg: 0, compareVirtualSwaths: true,
            planningParameterOrigin: "REPRESENTATIVE_SIMULATION_ASSUMPTIONS",
            intrinsicCalibrationVerified: false, calibrationSourceReference: model.source
        },
        aircraft: {
            id: vehicleId, recordOrigin: vehicle.recordOrigin, referenceModelId: model.id,
            referenceTypeId: model.typeId, referenceCatalogVersion: schemaVersion,
            configurationId: vehicle.configurationId, configurationVersion: vehicle.configurationVersion
        }
    };
}

function modelsForType(typeId) {
    return models.filter(function(item){return item.typeId===typeId;});
}
function typeForFamily(family) {
    var map = {MULTIROTOR:"UAV-TYPE-001",FIXED_WING:"UAV-TYPE-002",VTOL:"UAV-TYPE-003",HALE:"UAV-TYPE-004",CARGO:"UAV-TYPE-005",DIB:"UAV-TYPE-006",RELAY:"UAV-TYPE-007",INSPECTION:"UAV-TYPE-008",SAR:"UAV-TYPE-009",MULTI_MISSION:"UAV-TYPE-010"};
    return map[family] || "";
}


 // Uniform reference cards for every catalogue model. Missing values remain null.
 // No card is an approved operational configuration or an executable SIL fixture.
 function passportCard(modelId) {
     var m = modelById(modelId);
     if (!m) return null;
     var t = typeById(m.typeId);
     function field(key) {
         var v = m[key];
         return { value: v === undefined ? null : v,
                  evidence: v === undefined || v === null ? "UNKNOWN" : "CATALOG_REFERENCE",
                  source: v === undefined || v === null ? "" : m.source };
     }
     function group(keys) {
         var out = {};
         for (var i = 0; i < keys.length; ++i) out[keys[i]] = field(keys[i]);
         return out;
     }
     var card = {
         schemaVersion: "UAV-PASSPORT-CARD-001", catalogRevision: catalogRevision,
         modelId: m.id, manufacturer: m.manufacturer, model: m.model,
         typeId: m.typeId, motionClass: t ? t.family : "UNKNOWN",
         sourceReference: m.source, evidence: "CATALOG_REFERENCE",
         physicalFlightApproved: false, simulationReady: false,
         mass: group(["massKg","massWithBatteryKg","mtowKg","maxPayloadKg","wingspanM"]),
         motion: group(["maxSpeedMps","cruiseSpeedMps","minimumSpeedMps","maximumAscentSpeedMps","maximumDescentSpeedMps","minimumTurnRadiusM","maximumLateralAccelerationMps2","maximumBankAngleRad","brakingAccelerationMps2"]),
         environment: group(["maxWindMps","sustainedWindMps","gustWindMps","groundWindLimitMps","maxAltitudeAglM","maxAltitudeMslM","temperature","ip"]),
         energy: group(["battery","batteryEnergyWh","maxFlightTimeMin","maxHoverTimeMin","maxFlightRangeKm"]),
         equipment: group(["gnss","rtk","payload","cameraWidthPx","cameraHeightPx","focalLengthMm","pixelPitchUm","minimumCaptureIntervalS"]),
         unresolved: (m.unknowns || []).slice(), notes: m.note || ""
     };
     if (m.id === "DJI-MAVIC-3E") {
         var ref = virtualMt01Reference("VIRTUAL", ["MT-01"]);
         if (ref && ref.passport) card.standardConfigurationReference = ref.passport;
     }
     return card;
 }
 function passportCards() {
     return models.map(function(m) { return passportCard(m.id); });
 }

// Each model owns its module list. These are catalogue preferences only.
// Entry: modules, source heading, optional source override, document indices.
var moduleIndex = {
    "DJI-M350-RTK": ["Zenmuse H30 / H30T|Zenmuse H20 / H20T / H20N|Zenmuse P1|Zenmuse L1 / L2|Zenmuse S1|Zenmuse V1","Supported DJI Gimbals","https://enterprise.dji.com/matrice-350-rtk/specs",3,2],
    "DJI-M300-RTK": ["Zenmuse H20 / H20T|Zenmuse XT2 / XT S|Zenmuse Z30|Zenmuse P1|Zenmuse L1","Supported DJI Gimbals",""],
    "DJI-M30": ["Широкоугольная камера|Зум-камера|Лазерный дальномер","Wide Camera","https://enterprise.dji.com/matrice-30/specs",4,5],
    "DJI-M30T": ["Широкоугольная камера|Зум-камера|Тепловизор|Лазерный дальномер","Wide Camera","https://enterprise.dji.com/matrice-30/specs",4,5],
    "DJI-M4E": ["Широкоугольная камера|Средняя телекамера|Телекамера|Лазерный дальномер|AS1|AL1","Camera","",8,7,9],
    "DJI-M4T": ["Широкоугольная камера|Средняя телекамера|Телекамера|Тепловизор|Лазерный дальномер|AS1|AL1","Camera","",8,7,9],
    "DJI-MAVIC-3E": ["Широкоугольная камера|Телекамера|RTK|Громкоговоритель","Wide Camera","",0,1],
    "DJI-MAVIC-4-PRO": ["Hasselblad 100 Мп|Средняя телекамера 48 Мп|Телекамера 50 Мп","Camera",""],
    "DJI-AIR-3S": ["Широкоугольная камера|Средняя телекамера","Camera",""],
    "DJI-MINI-4-PRO": ["Камера","Image Sensor",""],
    "DJI-M30D": ["Широкоугольная камера|Телекамера","Aircraft - Wide-Angle Camera","https://enterprise.dji.com/dock-2/specs",10,11],
    "DJI-M30TD": ["Широкоугольная камера|Телекамера|Тепловизор","Aircraft - Wide-Angle Camera","https://enterprise.dji.com/dock-2/specs",10,11],
    "DJI-MAVIC-3T": ["Широкоугольная камера|Телекамера|Тепловизор|RTK|Громкоговоритель","Wide Camera","",0,1],
    "AUTEL-EVO-MAX-4T": ["Fusion 4T","Fusion 4T","https://shop.autelrobotics.com/pages/evo-max-4t-aircraft"],
    "WINGTRAONE-GEN2": ["RGB|LiDAR|Мультиспектральная камера","Sensors",""],
    "TRINITY-PRO": ["Phase One P5|Sony ILX-LR1|Qube 640|Oblique D2M","Phase One P5","https://quantum-systems.com/us/cameras-overview-trinity-pro/"],
    "GEOSCAN-201-GEO": ["Фотограмметрическая камера 45 Мп|Geoscan Pollux","Модернизированная фотограмметрическая камера",""],
    "GEOSCAN-401-GEO": ["Фотограмметрическая камера","Upgraded photogrammetric camera","https://www.geoscan.ru/en/products/geoscan401/geo"],
    "GEOSCAN-701": ["Sony RX1R II|Geoscan Pollux","Geoscan Pollux",""],
    "GEOSCAN-801": ["Камера видимого спектра|Тепловизор 640×512|Трёхосевой подвес","Камера видимого спектра",""],
    "GEOSCAN-GEMINI": ["Фотокамера 24 Мп","Фотокамера",""],
    "SUPERCAM-S150": ["Фотокамера 20 / 24 / 42 Мп|Видеокамера|Тепловизор","Фотокамера",""],
    "SUPERCAM-S350": ["Фотокамера 20 / 24 / 42 / 60 Мп|Видеокамера|Тепловизор|Мультиспектральная камера","Payload options","https://en.supercam.aero/catalog/supercam-s350"],
    "SUPERCAM-SX350": ["Фотокамера 20 / 24 / 42 / 60 Мп|Видеокамера|Тепловизор","Payload options","https://en.supercam.aero/catalog/supercam-sx350"],
    "ALBATROS-M5": ["Фотокамера|Видеокамера|Тепловизор","Максимальная масса полезной нагрузки",""]
};
var manufacturerPdfs = [
    "https://dl.djicdn.com/downloads/DJI_Mavic_3_Enterprise/20250916/DJI_Mavic_3_Enterprise_Series_User_Manual_EN.pdf",
    "https://dl.djicdn.com/downloads/DJI_Mavic_3_Enterprise/20250916/DJI_Mavic_3_Enterprise_Series_Disclaimer_%26_Safety_Guidelines.pdf",
    "https://dl.djicdn.com/downloads/matrice_350_rtk/Matrice_350_RTK_Safety_Guidelines_Multi.pdf",
    "https://terra-1-g.djicdn.com/6189933d30024fc1b331bffe4fe41837/matrice-350-rtk/UM/20261203/Matrice_350_RTK_User_Manual_v1.2_en.pdf",
    "https://terra-1-g.djicdn.com/6189933d30024fc1b331bffe4fe41837/matrice-30/UM/20261203/Matrice_30_Series_User_Manual_v2.2_en.pdf",
    "https://dl.djicdn.com/downloads/matrice-30-series/20230918/Matrice30_Series_DISCLAIMER_AND_SAFETY_GUIDELINES_v2.0.pdf",
    "https://dl.djicdn.com/downloads/matrice-30-series/20230918/Matrice30_Series_Intelligent_Flight_Battery_Safety_Guidelines_v2.0.pdf",
    "https://terra-1-g.djicdn.com/6189933d30024fc1b331bffe4fe41837/matrice-4-series/SG/DJI_Matrice_4_Series_Disclaimer_and_Safety_Guidelines.pdf",
    "https://terra-1-g.djicdn.com/6189933d30024fc1b331bffe4fe41837/matrice-4-series/UM/DJI_Matrice_4_Series_User_Manual_en.pdf",
    "https://terra-1-g.djicdn.com/6189933d30024fc1b331bffe4fe41837/matrice-4-series/UM/DJI_AS1_Speaker_and_DJI_AL1_SpotLight_User_Manual_v1.2.pdf",
    "https://dl.djicdn.com/downloads/DJI_Dock_2/User_Manual/20260312/DJI_Dock_2_user_manual_en.pdf",
    "https://dl.djicdn.com/downloads/DJI_Dock_2/20240326/DJI%20Dock%202_Safety_Guidelines_Multi.pdf"
];

function documentsFor(id) {
    var m = modelById(id), row = moduleIndex[id];
    if (!m || !row) return [];
    var list = [{ name:id==="TRINITY-PRO" ? "Каталог оборудования" : "Характеристики модели", url:row[2] || m.source }];
    var titles = ["Руководство по эксплуатации", "Ограничения безопасности", "Руководство AS1 и AL1"];
    for (var i=3;i<row.length;i++) list.push({name:titles[i-3],url:manufacturerPdfs[row[i]]});
    if (id==="DJI-MAVIC-3E" || id==="DJI-MAVIC-3T")
        list.push({name:"Модули RTK и громкоговоритель · стр. 46",url:manufacturerPdfs[0]+"#page=46"});
    var consumer={"DJI-AIR-3S":"air-3s","DJI-MINI-4-PRO":"mini-4-pro","DJI-MAVIC-4-PRO":"mavic-4-pro"};
    if (consumer[id]) list.push({name:"Руководства и обновления",url:"https://www.dji.com/"+consumer[id]+"/downloads"});
    if (id==="TRINITY-PRO") list.push({name:"Техническая спецификация",url:"https://lp.quantum-systems.com/hubfs/Downloadables/QS_INT_Trinity_Pro_Techsheet_241015_Screen.pdf#page=2"});
    if (id==="AUTEL-EVO-MAX-4T") list.push({name:"Руководство по эксплуатации",url:"https://www.autelrobotics.com/wp-content/uploads/2025/08/EVO-Max-Series-Multi-rotor-Drone-User-Manual_V1.3.0.pdf"});
    if (id==="GEOSCAN-701") list.push({name:"Руководство по эксплуатации",url:"https://download.geoscan.ru/site-files/701/Geoscan_701_Manual.pdf"});
    if (id==="DJI-M300-RTK") list.push({name:"Загрузки производителя",url:"https://enterprise.dji.com/matrice-300/downloads"});
    if (row.length>3) list.push({name:"Обновления производителя",url:list[0].url.replace(/\/specs$/, "/downloads")});
    return list;
}

function modulesFor(id) {
    var m=modelById(id), row=moduleIndex[id];
    if (!m || !row) return [];
    var mavic=id==="DJI-MAVIC-3E" || id==="DJI-MAVIC-3T", e=id==="DJI-MAVIC-3E";
    var result=[], names=row[0].split("|");
    var base=row[2] || m.source;
    function put(name, heading, facts, options, label) {
        result.push({name:name, heading:heading, source:base, facts:facts,
                     options:options || ["Не задано","В составе","Не используется"],
                     setting:label || "Комплектация"});
    }
    names.forEach(function(name) {
        var heading=row[1], facts=[], options, label;
        if (mavic && name==="Широкоугольная камера") {
            facts=[["Матрица",e?"4/3 CMOS · 20 Мп":"1/2 CMOS · 48 Мп"],["Разрешение",e?"5280 × 3956":"8000 × 6000"],
                   ["Затвор",e?"Механич. / электронный":"Электронный"],["Интервал JPEG",e?"от 0,7 с":"от 2 с при 12 Мп"],
                   ["Экв. фокусное","24 мм"],["Диафрагма",e?"f/2,8–11":"f/2,8"]];
            options=e?["Не задано","JPEG","JPEG + RAW"]:["Не задано","12 Мп","48 Мп"];
            label=e?"Формат фото":"Разрешение";
        } else if (mavic && name==="Телекамера") {
            heading="Tele Camera";
            facts=[["Матрица","1/2 CMOS · 12 Мп"],["Разрешение","4000 × 3000"],["Экв. фокусное","162 мм"],["Диафрагма","f/4,4"]];
        } else if (name==="RTK") {
            heading="GNSS"; facts=[["Интерфейс","PSDK"],["GLONASS","При включённом RTK"]];
        } else if (name==="Громкоговоритель") {
            heading="Speaker"; facts=[["Интерфейс","PSDK"],["Назначение","Трансляция звука"]];
            options=["Не задано","Прямой эфир","Воспроизведение"];
            label="Режим";
        } else if (name==="AL1" || name==="AS1") {
            facts=[["Назначение",name==="AL1"?"Прожектор":"Громкоговоритель"]];
            heading=name;
        } else if (name==="Тепловизор" && id.indexOf("DJI-")===0) {
            heading=id==="DJI-M30TD"?"Aircraft - Infrared Camera":id==="DJI-M4T"?"Infrared Thermal Camera":"Thermal Camera";
            facts=[["Диапазон","Инфракрасный"],["Базовое разрешение","640 × 512"]];
        } else if (name==="Лазерный дальномер") {
            heading="Laser Module";
            facts=[["Назначение","Измерение расстояния"]];
        } else if (name.indexOf("Zenmuse")===0) {
            facts=[["Крепление","Сменный подвес"]];
            options=["Не задано"].concat(name.replace("Zenmuse ","").split(" / "));
            label="Модификация";
        } else if (name==="Зум-камера") heading="Zoom Camera";
        else if (name==="Телекамера" && id.indexOf("DJI-M30")===0) heading="Aircraft - Tele Camera";
        var sensors = {
            "DJI-M30":["1/2 · 12","1/2 · 48"],
            "DJI-M30T":["1/2 · 12","1/2 · 48"],
            "DJI-M4E":["4/3 · 20","1/1,3 · 48","1/1,5 · 48"],
            "DJI-M4T":["1/1,3 · 48","1/1,3 · 48","1/1,5 · 48"],
            "DJI-MAVIC-4-PRO":["4/3 · 100","1/1,3 · 48","1/1,5 · 50"],
            "DJI-AIR-3S":["1 · 50","1/1,3 · 48"],
            "DJI-MINI-4-PRO":["1/1,3 · 48"],
            "DJI-M30D":["4/3 · 20","1/2 · 12"],
            "DJI-M30TD":["1/1,32 · 48","1/2 · 12"]
        };
        var camera=sensors[id] && sensors[id][names.indexOf(name)];
        if (camera) {
            var spec=camera.split(" · ");
            facts=[["Матрица",spec[0]+"″ CMOS"],["Разрешение",spec[1]+" Мп"]];
        }
        if (id.indexOf("SUPERCAM-")===0 && name==="Видеокамера") {
            facts=[["Сигнал","PAL / HD"],["Оптическое увеличение",id==="SUPERCAM-S150"?"10×":"10× / 33×"]];
        }
        if (id==="GEOSCAN-GEMINI" && name.indexOf("Фотокамера")===0)
            facts=[["Объектив","20 мм"],["Затвор","Механический"]];
        if (id==="GEOSCAN-801" && name.indexOf("Тепловизор")===0)
            facts=[["Спектр","8–14 мкм"],["Разрешение","640 × 512"]];
        if (id==="TRINITY-PRO") {
            heading=name;
            facts=[["Тип",name==="Qube 640"?"LiDAR":name==="Oblique D2M"?"Наклонная камера":"RGB"],["Установка","Сменный модуль"]];
        }
        if (id==="WINGTRAONE-GEN2") heading=name==="RGB"?"RGB":name==="LiDAR"?"LIDAR":"Multispectral";
        if (!facts.length) facts=[["Платформа",m.model],["Категория",m.category]];
        put(name,heading,facts,options,label);
        if (mavic && (name==="RTK" || name==="Громкоговоритель"))
            result[result.length-1].source=manufacturerPdfs[0]+"#page=46";
        if (name==="AS1" || name==="AL1") result[result.length-1].source=manufacturerPdfs[9];
    });
    if (m.gnss || m.rtk) put("Навигация", "GNSS", [["Системы",m.gnss || "Не указаны"],["RTK",mavic?"Опция":m.rtk || "Не указано"]]);
    var dock=id==="DJI-M30D" || id==="DJI-M30TD";
    var m30=id==="DJI-M30" || id==="DJI-M30T";
    var small=id==="DJI-AIR-3S" || id==="DJI-MINI-4-PRO";
    if (dock || small || id==="DJI-M4E" || id==="DJI-M4T")
        put("Стабилизация",dock?"Aircraft - Gimbal":"Gimbal",[["Подвес","Трёхосевой"],["Оси","Наклон, крен, поворот"]]);
    if (dock || small || m30 || id==="DJI-M350-RTK" || id==="DJI-M300-RTK") {
        var systems=small || dock ? "Sensing" : m30 ? "Vision Systems":"Vision System";
        put("Обнаружение препятствий",dock?"Aircraft - Sensing":systems,
            dock ? [["Обзор","Шесть направлений"],["Слепая зона","10° сверху сзади"]] : [["Датчики","Оптические"],["Дополнительно",id==="DJI-AIR-3S"?"Передний LiDAR":"ИК-датчики"]]);
        var radio=small?"O4":id==="DJI-M300-RTK"?"OcuSync Enterprise":"O3 Enterprise";
        put("Управление и связь",dock?"Aircraft - Video Transmission":small?"Video Transmission":radio,
            [["Передача видео",radio],["Производитель","DJI"]]);
    }
    if (mavic) {
        put("Обнаружение препятствий","Sensing",[["Обзор","Всенаправленный"],["Нижний датчик","Инфракрасный"],["Измерение спереди","0,5–20 м"],["Обнаружение спереди","0,5–200 м"]]);
        put("Управление и связь","Video Transmission",[["Передача видео","DJI O3 Enterprise"]]);
        put("Стабилизация","Gimbal",[["Подвес","Трёхосевой"],["Наклон",e?"−135…100°":"−135…45°"],["Крен","±45°"],["Поворот","±27°"]]);
    }
    return result;
}

function sectionTerms(id,index) {
    var m=modelById(id);
    if (!m) return [];
    var names;
    if (m.manufacturer==="DJI") {
        names=[["Max Takeoff Weight","Takeoff Weight"],["Max Ascent Speed","Max Ascent/Descent Speed"],
               ["Max Wind Speed Resistance","Max Wind Resistance"],["Max Flight Time","Max Flight Time (without wind)"]][index];
    } else if (id==="WINGTRAONE-GEN2" || id==="AUTEL-EVO-MAX-4T" || id.indexOf("SUPERCAM-S3")===0 || id==="SUPERCAM-SX350" || id==="GEOSCAN-401-GEO") {
        names=[["Weight","Takeoff weight","Maximum takeoff weight"],["Cruise speed","Flight speed"],["Wind resistance","Maximum wind speed"],["Flight time","Max flight time","Flight duration"]][index];
    } else {
        names=[["Масса","Взлетная масса","Максимальная взлетная масса"],["Скорость полета","Крейсерская скорость","Максимальная скорость"],["Максимальная скорость ветра","Рабочая температура"],["Продолжительность полета","Время полета","Максимальная продолжительность полета"]][index];
    }
    return names.map(function(name){return {names:[name]};});
}
