#pragma once

// Version 2: deterministic action/object relations; independent of inference implementation.
namespace MissionIntentOntology {
inline constexpr int version = 2;
struct IntentRelation { const char *action; const char *actionPattern; const char *object; const char *objectPattern; const char *id; };
inline constexpr IntentRelation ontology[] = {
    {"MAP", "картограф|составить.{0,12}карт|измерить.{0,12}площад|map", "AREA", "территор|участ|местност|площад|area", "MT-01"},
    {"MODEL", "постро|созда|воссозда|получить|build|create", "MODEL_3D", "3d|3-д|трехмерн|облак.{0,10}точек|объемн.{0,10}модел", "MT-02"},
    {"INSPECT", "провер|осмотр|осмотрет|обслед|инспекц|диагност|inspect", "INFRASTRUCTURE", "автодорог|дорог|магистрал|трасс|мост|путепровод|железнодорож|рельс|трубопровод|газопровод|нефтепровод|лэп|электропередач|опор|здан|фасад|кровл|сооружен|инфраструктур|road|bridge|pipeline", "MT-03"},
    {"INSPECT_DAMAGE", "провер|выяв|обнаруж|зафиксир|обслед", "INFRASTRUCTURE_DAMAGE", "обрыв.{0,12}провод|коррози.{0,20}опор|поврежден.{0,20}(?:провод|опор)", "MT-03"},
    {"TRACK_PROGRESS", "контрол|отслед|отслеж|мониторинг|оцен|track", "CONSTRUCTION", "строительств|возведен|стройплощад|строительн.{0,10}работ|construction", "MT-04"},
    {"GUARD", "охраня|контрол|патрул|наблюд|guard", "BOUNDARY", "периметр|огражден|забор|границ|boundary", "MT-05"},
    {"SEARCH", "найти|поиск|разыск|отыск|обнаруж|search", "PERSON", "человек|людей|пострадавш|турист|пропавш|ребен|person", "MT-06"},
    {"DETECT", "найти|выяв|обнаруж|контрол|мониторинг|detect", "FIRE", "возгоран|пожар|задым|очаг.{0,10}огня|fire", "MT-07"},
    {"OBSERVE_NATURE", "наблюд|мониторинг|контрол|оцен|подсчет|учет|observe", "NATURE", "животн|птиц|лес|водоем|экосистем|загрязнен|wildlife", "MT-08"},
    {"ASSESS_CROP", "оцен|провер|мониторинг|выяв|измер|assess", "CROP", "посев|всход|урожай|сорняк|сельхоз|crop", "MT-09"},
    {"TRANSPORT", "достав|перевез|перевоз|транспортир|deliver", "PAYLOAD", "груз|посыл|лекарств|медикамент|товар|оборудован|cargo", "MT-10"},
    {"PROVIDE_LINK", "обеспеч|восстанов|расшир|ретрансляц|усил|provide", "COMMUNICATION", "радиосвяз|связь|радиопокрыти|сигнал|coverage", "MT-11"},
    {"CAPTURE_MEDIA", "снять|снимать|записать|создать|film", "MEDIA", "видео|ролик|фильм|панорам|video", "MT-12"},
    {"DETECT_UAV", "обнаруж|выяв|отслед|сопровожд|detect", "OTHER_UAV", "чуж.{0,10}бпла|неизвестн.{0,10}дрон|несанкционирован.{0,15}беспилотник|unknown drone", "MT-13"}
};

}
