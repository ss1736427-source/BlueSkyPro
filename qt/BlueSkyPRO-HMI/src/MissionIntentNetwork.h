#pragma once
#include "MissionIntentWeights.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <string>
#include <unordered_map>
#include <unordered_set>

namespace MissionIntentNetwork {
// Class 0 abstains, 1..13 are suggestions, 14..18 are clarification classes.
// Caller supplies case-folded, whitespace-normalized text. No external runtime.
inline int predict(const std::u16string& text)
{
    using namespace IntentWeights;
    if (text.empty() || text.size()>512) return 0;
    static const auto ids=[] {
        std::unordered_map<std::u16string,size_t> result;
        std::u16string words(vocabulary);
        for (size_t i=0;i<words.size();i+=4)
            result.emplace(words.substr(i,3),i/4);
        return result;
    }();
    if (ids.size()*32!=sizeof(hidden)) return 0;
    std::unordered_set<std::u16string> features;
    for (size_t i=0;i<text.size();) {
        auto end=text.find(u' ',i);
        if (end==text.npos) end=text.size();
        auto word=u"^"+text.substr(i,end-i)+u"$";
        for (size_t j=2;j<word.size();++j) features.insert(word.substr(j-2,3));
        i=end+1;
    }
    std::array<double,32> h{};
    size_t count=0;
    for (const auto& gram : features) {
        const auto it=ids.find(gram);
        if (it==ids.end()) continue;
        ++count;
        for (size_t j=0;j<h.size();++j) h[j]+=hidden[it->second*32+j];
    }
    if (count<3 || count<features.size()*.32) return 0;
    const auto scale=hiddenScale/std::sqrt(double(count));
    for (size_t j=0;j<h.size();++j)
        h[j]=std::max(0.,h[j]*scale+bias[j]*biasScale);
    std::array<double,18> logits{};
    for (size_t k=0;k<logits.size();++k) {
        logits[k]=prior[k]*priorScale;
        for (size_t j=0;j<h.size();++j)
            logits[k]+=h[j]*out[j*logits.size()+k]*outScale;
    }
    const auto best=std::max_element(logits.begin(),logits.end());
    double sum=0;
    for (double score:logits) sum+=std::exp(score-*best);
    return 1./sum>=.80 ? int(best-logits.begin())+1 : 0;
}
}
