// Run with node test-review.cjs. Uses the exact script embedded in Review.html.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const html=fs.readFileSync(__dirname+'/Review.html','utf8');
const scripts=Array.from(html.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g),m=>m[1]);
assert.equal(scripts.length,2);
const api=vm.runInNewContext(scripts[0]+'\n;({newReview,update,attest,approve,hold,resume,revoke,complete,raw,sampleKey})');
const {newReview,update,attest,approve,hold,resume,revoke,complete,raw,sampleKey}=api;
function reviewed(){
 const r=newReview();
 sampleKey.forEach((s,i)=>{if(raw[i]!==s)update(r,i,'edit',s);update(r,i,'check')});
 attest(r,true);return r
}
let tests=0;
function test(title,f){f();console.log('PASS',title);tests++}
function publish(r,save=()=>true){return approve(r,r.revision,save)}
test('No draft published',()=>{let r=newReview();assert.equal(publish(r),'blocked');assert.equal(r.published,null)});
test('Correction is not approval',()=>{const r=reviewed();assert.equal(r.published,null);assert.equal(raw[2],'12,950.00')});
test('Missing page confirmation',()=>{const r=reviewed();attest(r,false);assert.equal(publish(r),'blocked')});
test('Typing resets checks',()=>{const r=reviewed();update(r,3,'edit','Payment released');assert(!r.full&&!r.lines[3].checked);assert.equal(publish(r),'blocked')});
test('Illegible holds publication',()=>{const r=reviewed();update(r,2,'unclear');update(r,2,'check');attest(r,true);assert.equal(publish(r),'blocked')});
test('Whitespace cannot pass',()=>{const r=reviewed();update(r,0,'edit',' ');update(r,0,'check');assert(!complete(r))});
test('Held draft resumes without data loss',()=>{const r=reviewed();hold(r);assert.equal(publish(r),'blocked');resume(r);assert(!r.full);assert.equal(r.lines[2].value,sampleKey[2])});
test('Stale revision',()=>{const r=reviewed();assert.equal(approve(r,r.revision-1,()=>true),'blocked')});
test('Training key catches two missed edits',()=>{const r=newReview();raw.forEach((s,i)=>update(r,i,'check'));attest(r,true);assert.equal(publish(r),'mismatch');assert(!r.lines[2].checked&&!r.lines[3].checked);assert.equal(r.published,null)});
test('Failed save retains edits and permits retry',()=>{const r=reviewed();assert.equal(publish(r,()=>false),'failed');assert.equal(r.published,null);assert.equal(r.lines[3].value,sampleKey[3]);assert.equal(publish(r),'approved')});
test('One frozen publication',()=>{const r=reviewed();assert.equal(publish(r),'approved');assert(Object.isFrozen(r.published));assert.deepEqual(r.published,sampleKey);assert.equal(publish(r),'blocked')});
test('Withdrawal removes current text',()=>{const r=reviewed();publish(r);revoke(r);assert.equal(r.published,null);assert(!complete(r))});
test('Control wiring with minimal DOM stand-in',()=>{
 const ids={};
 function element(){return {classList:{toggle(){}},appendChild(child){ids[child.id]=child},style:{},setAttribute(){},scrollIntoView(){},focus(){},select(){},clientWidth:550,clientHeight:590,offsetHeight:550,offsetTop:20,offsetWidth:460}}
 const scan=s=>{for(const m of s.matchAll(/id="([^"]+)"/g))ids[m[1]]=make()};
 function make(){let e=element();Object.defineProperty(e,'innerHTML',{set:scan});return e}
 scan(html.split('<script')[0]);
 const ctx={window:{addEventListener(){}},matchMedia:()=>({matches:false}),document:{createElement:make,getElementById:id=>ids[id]}};
 vm.runInNewContext(scripts.join('\n'),ctx);
 assert(ids.approve.disabled);
 for(let i=0;i<5;i++){const t=ids['value'+i];t.value=sampleKey[i];t.oninput({target:t});ids['check'+i].onclick()}
 assert(!ids.whole.disabled);ids.whole.checked=true;ids.whole.onchange({target:ids.whole});assert(!ids.approve.disabled);
 ids.approve.onclick();assert.equal(ids.status.textContent,'Approved in demo');ids.hold.onclick();assert(ids.approve.disabled)
});
console.log(tests,'prototype tests passed. Native app, storage, security and layout require separate tests.');

