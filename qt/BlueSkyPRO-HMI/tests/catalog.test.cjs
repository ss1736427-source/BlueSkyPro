// Run with node tests/catalog.test.cjs from the HMI directory.
const fs = require('node:fs'), vm = require('node:vm'), path = require('node:path');
const assert = require('node:assert/strict');
const api = {};
vm.runInNewContext(fs.readFileSync(path.join(__dirname,'../qml/UavReferenceCatalog.js'),'utf8').replace('.pragma library',''),api);
assert.equal(api.models.length,25);
for (const m of api.models) {
    const modules = api.modulesFor(m.id), docs = api.documentsFor(m.id);
    assert.ok(modules.length && docs.length,m.id);
    assert.equal(new Set(docs.map(x=>x.url)).size,docs.length);
    assert.equal(new Set(modules.map(x=>x.name)).size,modules.length);
    for (const item of modules) {
        assert.ok(item.options.length && item.facts.length && item.heading,m.id);
        assert.equal(new URL(item.source).protocol,'https:');
    }
    for (const d of docs) assert.equal(new URL(d.url).protocol,'https:');
    for(let i=0;i<4;i++) assert.ok(api.sectionTerms(m.id,i).length);
    assert.equal(api.passportCard(m.id).physicalFlightApproved,false);
}
assert.equal(api.virtualMt01Reference('PHYSICAL',['MT-01']),null);
assert.ok(!api.modulesFor('DJI-MAVIC-3E').some(x=>x.name==='Тепловизор'));
assert.ok(api.modulesFor('DJI-MAVIC-3T').some(x=>x.name==='Тепловизор'));
