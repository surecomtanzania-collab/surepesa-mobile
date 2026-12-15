import test from 'node:test';
import assert from 'node:assert/strict';
import {createSandboxProviderAdapter} from '../src/provider-adapter.mjs';
const adapter=createSandboxProviderAdapter('sandbox');
const id='f596d700-5430-42a4-8e21-94de3ebd7245';
const base={provider:'M-Pesa',sampleRef:'SAMPLE-MPESA',confirmed:true,sampleOutcome:'APPROVED'};
const now=new Date('2026-12-15T00:00:00Z');
test('provider catalog exposes no live capabilities and refuses production mode',()=>{
  assert.throws(()=>createSandboxProviderAdapter('production'));
  const providers=adapter.catalog('WAKALA');
  assert.ok(providers.some(p=>p.provider==='M-Pesa'));
  assert.ok(!providers.some(p=>p.provider==='Selcom'));
  assert.ok(providers.every(p=>!p.liveEnabled&&Object.values(p.liveCapabilities).every(v=>v===false)));
});
test('authorization validates explicit synthetic consent and exact request fields',()=>{
  assert.equal(adapter.authorizeSample('WAKALA',base).state,'SAMPLE_VERIFIED');
  for(const [sampleOutcome,state] of [['PENDING','SAMPLE_PENDING'],['DENIED','SAMPLE_DENIED'],['UNAVAILABLE','SAMPLE_UNAVAILABLE']]){
    assert.equal(adapter.authorizeSample('WAKALA',{...base,sampleOutcome}).state,state);
  }
  for(const invalid of [{...base,confirmed:false},{...base,sampleRef:'0712345678'},
    {...base,sampleRef:'SAMPLE-AGENCY'},{...base,sampleRef:'SAMPLE-MIXX'},
    {...base,provider:'Selcom'},{...base,owner:'other'},{...base,pin:'fixture'},
    {...base,sampleOutcome:'toString'},{...base,sampleOutcome:'SUCCESS'}]){
    assert.throws(()=>adapter.authorizeSample('WAKALA',invalid));
  }
  assert.equal(adapter.authorizeSample('BUSINESS',{...base,sampleRef:'SAMPLE-AGENCY'}).state,'SAMPLE_VERIFIED');
});
test('Wakala catalog identifiers resolve to the selected agency and outlet',()=>{
  for(const row of adapter.catalog('WAKALA')){
    for(const [identifierType,identifier] of Object.entries(row.sampleAgencyIdentifiers)){
      const result=adapter.lookupAgency({provider:row.provider,identifierType,identifier});
      assert.equal(result.source,'SUREPESA_SANDBOX');
      assert.equal(result.match.sampleRef,row.sampleAgencyIdentifiers.AGENT_NUMBER);
      assert.equal(result.match.provider,row.provider);
      assert.equal(result.match.role,'AGENT');
      assert.equal(result.match.status,'SAMPLE_ACTIVE');
      assert.match(result.match.outletRef,/^SAMPLE-OUTLET-/);
    }
  }
  const query={provider:'Mixx by Yas',identifierType:'AGENCY_LINE',identifier:'SAMPLE-LINE-MIXX'};
  assert.equal(adapter.lookupAgency(query).match.outletName,'Kariakoo test outlet');
  assert.equal(adapter.lookupAgency({...query,provider:'M-Pesa'}).match,null);
  assert.throws(()=>adapter.lookupAgency({...query,provider:'CRDB'}));
  assert.throws(()=>adapter.lookupAgency({...query,identifier:'0712345678'}));
});
test('profile separates internal float from unavailable provider information',()=>{
  const p=adapter.profile('WAKALA',{id,provider:'M-Pesa',sample_ref:'SAMPLE-MPESA',
    state:'SAMPLE_ACTIVE',verified_at:now,float_minor:'95000000'},now.toISOString());
  assert.equal(p.sandboxFloatMinor,'95000000');
  assert.equal(p.agencyIdentity.outletName,'Mwenge test outlet');
  assert.equal(p.upstream.available,false);
  assert.equal(p.upstream.balanceMinor,null);
  assert.equal(p.upstream.history,null);
  assert.equal(p.upstream.commissions,null);
  assert.throws(()=>adapter.profile('WAKALA',{id,provider:'M-Pesa',state:'DISCONNECTED',verified_at:now,float_minor:'100'},now.toISOString()));
});
test('status never treats sample confirmation or handover as real provider success',()=>{
  const baseRecord={id,provider:'M-Pesa',amount_minor:'5000000'};
  const pending=adapter.transactionStatus('WAKALA',{...baseRecord,state:'AWAITING_PROVIDER'},now);
  const handover=adapter.transactionStatus('WAKALA',{...baseRecord,state:'AWAITING_CASH_HANDOVER'},now);
  const completed=adapter.transactionStatus('WAKALA',{...baseRecord,state:'SIMULATED_COMPLETED'},now);
  assert.equal(pending.phase,'PENDING');
  assert.equal(handover.phase,'CASH_HANDOVER_REQUIRED');
  assert.equal(completed.phase,'SAMPLE_COMPLETED');
  assert.equal(completed.actualPaymentConfirmed,false);
  assert.equal(completed.externalProviderStatus,'NOT_CONNECTED');
  assert.throws(()=>adapter.transactionStatus('WAKALA',{...baseRecord,state:'REAL_SUCCESS'},now));
  assert.equal(adapter.transactionStatus('BUSINESS',{...baseRecord,state:'CREATED',expires_at:new Date(now-1)},now).phase,'EXPIRED');
  assert.equal(adapter.transactionStatus('BUSINESS',{...baseRecord,state:'SIMULATED_CONFIRMED',financial_outcome:'SIMULATED_SETTLED'},now).phase,'SAMPLE_SETTLED');
});
