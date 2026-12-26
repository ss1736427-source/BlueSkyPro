"""Generate the offline advisory model. Python 3, numpy, scikit-learn 1.8.
Run with OPENBLAS_NUM_THREADS=1. Synthetic examples, no operator data.
Rows 1..13 match MT IDs. Remaining rows are clarification-only intents.
"""
import json, time
import numpy as np
from sklearn.neural_network import MLPClassifier

rows = """построить карту участка|сделать план местности|картографирование|ортофотоплан|составить карту|съемка для карты|карту района|map the landscape|mapping survey|orthomosaic|create a map
построить объемную модель|цифровой двойник здания|трехмерная модель|реконструкция в 3d|облако точек|3d съемка|3d reconstruction|digital twin|point cloud|3d model
осмотр трубопровода|инспекция моста|обследование дороги|трещины на фасаде|повреждения крыши|диагностика линии|проверка опор|инспекция инфраструктуры|check the bridge|inspect a roof|pipeline inspection|find structural damage
мониторинг строительства|контроль стройки|темпы застройки|стадия строительства|сверить график стройки|строительный прогресс|строительная площадка|construction progress|building site|track construction
патруль периметра|охрана участка|выявление нарушителей|охранять границу|патруль территории|контроль ограждения|пересечение забора|security patrol|perimeter watch|detect intruders
поиск группы|отыскать туристов|найти людей|спасти заблудившихся|поиск пропавших|поиск пострадавших|разыскать группу|найти группу туристов|люди потерялись|search for a group|missing hikers|rescue people|find lost tourists
обнаружить дым|найти возгорание|пожарный надзор|тление в лесу|очаг пожара|лес горит|задымление|fire watch|detect smoke|burning forest
загрязнение реки|учет зверей|наблюдать за животными|экология леса|экологический контроль|проверить качество воды|подсчет птиц|water pollution|wildlife census|environmental survey
здоровье растений|оценка урожая|осмотр посевов|анализ всходов|состояние культур|агромониторинг|индекс ndvi|crop health|field crops|vegetation index
доставка|перевезти посылку|привезти лекарства|доставить груз|перевозка груза|отправить посылку|перенести медикаменты|грузоперевозка|доставить|delivery|transport a parcel|carry supplies|deliver cargo
радиорелейная связь|восстановить связь|улучшить радиопокрытие|передавать сигнал|ретранслятор|обеспечить связь|расширить зону радиосвязи|relay signal|radio coverage|restore communications
съемка фильма|снять рекламу|панорамное видео|видеосъемка|фотосессия|снять ролик|кинопроизводство|film a video|aerial photography|shoot a movie
найти чужой дрон|обнаружить беспилотник|зафиксировать бпла|отслеживать чужие дроны|обнаружение бпла|выявить дрон|detect drones|unauthorized uav|spot a drone
утечка газа|обследование утечек газа|поиск утечки метана|выброс газа|утечки на газопроводе|измерить метан|газовая утечка|gas leak|methane emissions|gas leakage
разведка месторождений|поиск полезных ископаемых|минеральные ресурсы|рудное месторождение|геологоразведка|поиск минералов|mineral exploration|ore deposits|geological prospecting
обследование территории|наблюдение|осмотр территории|обзор территории|мониторинг участка|изучить местность|наблюдать|наблюдение за территорией|observe|area inspection|survey territory
обработка поля|опрыскивание|внесение удобрений|распылить состав|обработать поля|опрыскать посевы|обработка полей|spray crops|field treatment|apply fertilizer
неизвестно|сделать что-нибудь|просто летать|полет|привет|какая погода|ничего|тест|другое|test|fly around|hello|unknown""".splitlines()

def grams(text):
    return [word[i:i+3] for word in text.split() for word in ['^'+word+'$'] for i in range(len(word)-2)]

samples = [(s,i) for i,row in enumerate(rows) for s in row.split('|')]
vocab = sorted(set(g for s,_ in samples for g in grams(s)))
index = dict(zip(vocab, range(len(vocab))))
def encode(text):
    return [index[g] for g in set(grams(text)) if g in index]

rng = np.random.default_rng(42)
data, labels = [], []
for s,i in samples:
    ids = encode(s)
    for k in range(5):
        x = np.zeros(len(vocab))
        x[ids] = 1 if k==0 else rng.random(len(ids))>.22
        if not x.sum(): continue
        data.append(x/np.linalg.norm(x))
        labels.append(i)
net = MLPClassifier((32,), random_state=42, max_iter=400, learning_rate_init=.01, tol=.00002)
net.fit(data, labels)
assert len(rows) == 18 and all(len(g)==3 for g in vocab)
w,b,v,c = net.coefs_[0],net.intercepts_[0],net.coefs_[1],net.intercepts_[1]
weights = []
for m in (w,b,v,c):
    scale = abs(m).max()/127
    q = np.rint(m/scale).astype('int8')
    m[:] = q*scale
    weights.append((scale,q.flatten().tolist()))

def predict(text):
    ids=encode(text)
    if len(ids)<3 or len(ids)<len(set(grams(text)))*.32: return 0
    z=np.maximum(w[ids].sum(0)/np.sqrt(len(ids))+b,0)@v+c
    p=np.exp(z-z.max())
    return int(z.argmax()+1) if p.max()/p.sum()>=.80 else 0

cases = 'карта участка|объемная модель здания|проверить крышу дома|прогресс стройки|патрулирование периметра|поиск пропавшей группы|обнаружение дыма|загрязнение водоема|оценить урожай|доставка документов|ретрансляция сигнала|съемка ролика|обнаружить чужой дрон|проверка утечки газа|разведка полезных ископаемых|проверка территории|обработать поле'.split('|')
print('held out:',[predict(s) for s in cases])
print('en:', [predict(s) for s in ['lost hikers','cargo delivery','inspect roof','methane leak']])
print('regression:',[predict(s) for s in ['обследование на предмет утечки газа','поиск группы','разведка полезных ископаемых','обследование территории','обработка полей','доставка','наблюдение']])
start=time.perf_counter()
for _ in range(1000): predict(cases[5])
print('us', (time.perf_counter()-start)*1000, 'weights bytes',sum(m.size for m in (w,b,v,c)), 'tokens',len(vocab))
with open('MissionIntentWeights.h','w') as f:
    print('// Generated by train_intent.py. Trigrams, dense ReLU, softmax.\n#pragma once\nnamespace IntentWeights {',file=f)
    print('inline constexpr char16_t vocabulary[] = u'+json.dumps(' '.join(vocab),ensure_ascii=False)+';',file=f)
    for name,(scale,code) in zip(['hidden','bias','out','prior'],weights):
        print('inline constexpr double '+name+'Scale = '+repr(float(scale))+';',file=f)
        print('inline constexpr signed char '+name+'[] = {',file=f)
        for i in range(0,len(code),64): print(','.join(map(str,code[i:i+64]))+',',file=f)
        print('};',file=f)
    print('}',file=f)
