#include "MissionTaskModuleAdvice.h"
#include <cassert>
#include <set>
#include <iostream>
using namespace MissionTaskModuleAdvice;
std::set<int> ids(const Advice& a) {
    std::set<int> r; for(auto& x:a.modules) { assert(r.insert(x.id).second); assert(definition(x.id).id==x.id); }
    return r;
}
int main() {
    for (int i=1;i<=13;++i) {
        auto c=ids(recommend({i},{})); assert(c.count(12) && c.count(14) && !c.count(13));
    }
    const auto inspection=recommend({3},{Fact::Corridor,Fact::Detail,Fact::Product});
    assert(ids(inspection)==std::set<int>({4,8,10,12,14}));
    const auto combo=recommend({3,1,3},{Fact::Corridor});
    assert(ids(combo)==std::set<int>({3,4,8,10,12,14}));
    for(const auto& e: combo.modules) if(e.id==10) assert(e.templateIds==std::set<int>({1,3}));
    assert(ids(recommend({2},{}))==std::set<int>({10,12,14}));
    auto multi=recommend({1},{Fact::MultiUav}); assert(multi.multipleAircraftRequested && ids(multi).count(13));
    assert(ids(recommend({}, {Fact::Area})).empty());
    assert(ids(recommend({0,14}, {Fact::Area})).empty());
    assert(ids(recommend({3},{Fact::MandatoryPoint,Fact::Deadline,Fact::Repeat,Fact::Reacquire})).count(16));
    std::cout<<"Task module registry, all 13 templates, provenance, deduplication and explicit requirements PASS\n";
}
