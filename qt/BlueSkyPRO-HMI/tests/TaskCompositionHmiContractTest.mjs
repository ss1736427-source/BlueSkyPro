import fs from 'node:fs';
import assert from 'node:assert/strict';
import vm from 'node:vm';
const qml=fs.readFileSync(new URL('../qml/TaskCreation.ui.qml',import.meta.url),'utf8');
const main=fs.readFileSync(new URL('../qml/MainContent.qml',import.meta.url),'utf8');
const names=['selectionIds','updateModuleAdvice','scheduleRecommendations','refreshRecommendations',
 'moduleSummary','detailsText','toggleTemplate','templateId'];
function extract(name) {
    const start=qml.indexOf('function '+name+'(');
    assert.ok(start>=0);
    const body=qml.indexOf('{',start);
    let depth=0;
    for(let i=body;i<qml.length;i++){
        if(qml[i]==='{')depth++;
        if(qml[i]==='}') { if(--depth===0)return qml.slice(start,i+1); }
    }
    throw Error('unclosed function '+name);
}
const root={taskText:'mapping and inspection',selectedTemplateIndices:[],recommendedTemplateIds:[],
 alternativeTemplateIds:[], recommendationDetails:[],taskObjectives:[], reviewAcknowledged:false,
 analysisPending:false,detailsOpen:false, selectedModuleAdvice:{modules:[]}};
Object.defineProperty(root,'modulePreviewOnly',{get(){return root.selectedTemplateIndices.length===0&&root.alternativeTemplateIds.length===1}});
Object.defineProperty(root,'moduleList',{get(){return root.selectedModuleAdvice.modules||[]}});
let calls=[], pendingTimer=0;
function advice(text,ids) {
    calls.push([...ids]);
    return {selectedTemplateIds:[...ids],compatibilityStatus:'PENDING_VEHICLE_PAYLOAD_AND_CONSTRAINT_VALIDATION',
        modules:ids.map((id,i)=>({moduleId:'TM-'+i,label:'Module '+id,reason:'Task requirement'})),
        flightReleaseEligible:false};
}
let result={recommendations:[{templateId:'MT-01',label:'Mapping',reason:'Area'}],
 alternatives:[{templateId:'MT-03',label:'Inspection',reason:'Damage'}],
 needsClarification:true, clarificationPrompt:'Confirm inspection',objectives:[],
 moduleAdvice:advice(root.taskText,['MT-01'])};
const context=vm.createContext({root,missionTemplateResolver:{resolve(){return result},moduleAdvice:advice},
 recommendationTimer:{restart(){pendingTimer++}}});
for(const name of names) {
 vm.runInContext(extract(name),context);
 root[name]=context[name];
}
// QML root functions use implicit root/templateId lookups.
context.templateId=root.templateId;
root.refreshRecommendations();
assert.deepEqual(Array.from(root.selectionIds()),['MT-01']);
assert.deepEqual(Array.from(root.alternativeTemplateIds),['MT-03']);
assert.equal(root.recommendationNeedsClarification,true);
assert.ok(root.detailsText().includes('Inspection'));
root.toggleTemplate(2);
assert.deepEqual(Array.from(root.selectionIds()),['MT-01','MT-03']);
assert.deepEqual(calls.at(-1),['MT-01','MT-03']);
assert.equal(root.selectedModuleAdvice.flightReleaseEligible,false);
root.toggleTemplate(0);
assert.deepEqual(calls.at(-1),['MT-03']);
root.taskText='new task';
root.scheduleRecommendations();
assert.equal(pendingTimer,1);
assert.equal(root.analysisPending,true);
assert.equal(root.selectedTemplateIndices.length,0);
assert.equal(root.moduleList.length,0);
root.toggleTemplate(2);
assert.equal(root.selectedTemplateIndices.length,0);
result={recommendations:[],alternatives:[{templateId:'MT-03',label:'Inspection'}],
 needsClarification:true,clarificationPrompt:'Review',objectives:[]};
root.refreshRecommendations();
assert.equal(root.selectedTemplateIndices.length,0);
assert.ok(root.modulePreviewOnly);
assert.ok(root.moduleSummary().startsWith('Предлагаемые модули'));
assert.deepEqual(calls.at(-1),['MT-03']);
root.toggleTemplate(2);
assert.equal(root.modulePreviewOnly,false);
assert.deepEqual(Array.from(root.selectionIds()),['MT-03']);
assert.ok(qml.includes('if (root.recommendationNeedsClarification && !root.reviewAcknowledged)'));
assert.ok(qml.includes('root.confirmedModuleAdvice = Object.assign'));
assert.ok(qml.includes('root.selectedModuleAdvice.compatibilityStatus !== "MULTI_UAV_NOT_ADMITTED"'));
assert.ok(qml.includes('missionTemplateResolver.recordFeedback(root.taskText, suggested, confirmed)'));
assert.ok(main.includes('root.missionTaskModuleAdvice = taskCreation.confirmedModuleAdvice'));
assert.ok(qml.includes('interval: 300'));
console.log('HMI independent recommendations, manual module recomposition, pending input, advisory preview and explicit review PASS');
