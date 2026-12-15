import {providers,uuidPattern} from './security.mjs';

// This process is simulation-only. A live adapter must be implemented and
// reviewed separately; changing an environment flag cannot enable real money.
// Partner contract: server-owned authorization challenge/result, scoped account
// snapshot, submit(originalKey), lookup(originalKey/providerReference), and
// authenticated callback verification. No provider PINs, automatic cross-rail
// retry, client-authored success, or synthetic fallback in a real adapter.
const agencyServices=Object.freeze(['CASH_IN','CASH_OUT','SEND','ELECTRICITY','SCHOOL','BILL','AIRTIME','REFILL']);
const businessServices=Object.freeze(['COLLECTION','QR','SETTLEMENT','REFUND']);
const agencyBanks = new Set(['CRDB', 'NBC', 'NMB']);
const outcomes=Object.freeze({APPROVED:'SAMPLE_VERIFIED',PENDING:'SAMPLE_PENDING',
  DENIED:'SAMPLE_DENIED',UNAVAILABLE:'SAMPLE_UNAVAILABLE'});
// These aliases represent synthetic agency records, not real provider ID formats.
const agencyDirectory = Object.freeze({
  'M-Pesa': ['MPESA', 'Mwenge'],
  'Mixx by Yas': ['MIXX', 'Kariakoo'],
  'Airtel Money': ['AIRTEL', 'Sinza'],
  HaloPesa: ['HALO', 'Temeke'],
  CRDB: ['CRDB', 'Mlimani'],
  NBC: ['NBC', 'Posta'],
  NMB: ['NMB', 'Mbezi'],
});
function agencyIdentity(provider) {
  const [code, area] = agencyDirectory[provider];
  return {
    displayName: `Sample ${provider} agency`,
    outletName: `${area} test outlet`,
    outletRef: `SAMPLE-OUTLET-${code}`,
    role: 'AGENT',
    status: 'SAMPLE_ACTIVE',
  };
}
export class SampleProviderError extends Error {
  constructor(){super('Invalid synthetic provider connection');}
}
function supported(kind,provider){
  return ['WAKALA','BUSINESS'].includes(kind)&&providers.includes(provider)&&!(kind==='WAKALA'&&provider==='Selcom');
}
function permissions(kind){
  return kind==='WAKALA'?[...agencyServices]:[...businessServices];
}
export function createSandboxProviderAdapter(mode){
  if(mode!=='sandbox')throw new Error('Live provider adapters are not enabled');
  return Object.freeze({
    catalog(kind){
      if(!['WAKALA','BUSINESS'].includes(kind))throw new SampleProviderError();
      return providers.filter(p=>supported(kind,p)).map(provider=>({
        provider,mode:'SIMULATED',liveEnabled:false,
        requiresBankDevice:kind==='WAKALA'&&['NBC','CRDB','NMB'].includes(provider),
        sampleServices:kind==='WAKALA'&&['NBC','CRDB','NMB'].includes(provider)?['CASH_IN','CASH_OUT','SEND','ELECTRICITY','SCHOOL','BILL']:permissions(kind),
        ...(kind==='WAKALA'?{sampleAgencyIdentifiers:{
          AGENT_NUMBER:`SAMPLE-${agencyDirectory[provider][0]}`,
          ...(agencyBanks.has(provider)?{}:{AGENCY_LINE:`SAMPLE-LINE-${agencyDirectory[provider][0]}`}),
        }}:{}),
        liveCapabilities:{authorization:false,balances:false,history:false,tariffs:false,
          commissions:false,submit:false,status:false,callbacks:false},
      }));
    },
    lookupAgency(input) {
      const {provider, identifierType, identifier} = input ?? {};
      if (!input || Object.keys(input).length !== 3 || !Object.hasOwn(agencyDirectory, provider) ||
          !['AGENT_NUMBER', 'AGENCY_LINE'].includes(identifierType) ||
          typeof identifier !== 'string' || !/^SAMPLE-[A-Za-z0-9-]{1,30}$/.test(identifier)) {
        throw new SampleProviderError();
      }
      const [code] = agencyDirectory[provider];
      if (agencyBanks.has(provider) && identifierType === 'AGENCY_LINE') throw new SampleProviderError();
      const expected = identifierType === 'AGENT_NUMBER' ? `SAMPLE-${code}` : `SAMPLE-LINE-${code}`;
      const match = identifier.toUpperCase() === expected
        ? {provider, sampleRef: `SAMPLE-${code}`, ...agencyIdentity(provider)}
        : null;
      return {sandbox: true, source: 'SUREPESA_SANDBOX', match};
    },
    authorizeSample(kind,input){
      const fields=['provider','sampleRef','confirmed','sampleOutcome'];
      if(!input||Array.isArray(input)||typeof input!=='object'||
        Object.keys(input).length!==fields.length||Object.keys(input).some(k=>!fields.includes(k))||
        input.confirmed!==true||!supported(kind,input.provider)||
        typeof input.sampleRef!=='string'||!/^SAMPLE-[A-Za-z0-9-]{1,30}$/.test(input.sampleRef)||
        (kind==='WAKALA'&&input.sampleRef!==`SAMPLE-${agencyDirectory[input.provider][0]}`)||
        !Object.hasOwn(outcomes,input.sampleOutcome))throw new SampleProviderError();
      return Object.freeze({provider:input.provider,sampleRef:input.sampleRef,state:outcomes[input.sampleOutcome]});
    },
    profile(kind,row,observedAt){
      if(!row||!supported(kind,row.provider)||row.state!=='SAMPLE_ACTIVE'||
        !uuidPattern.test(row.id)||!row.verified_at)throw new SampleProviderError();
      const observed=row.float_minor;
      if(kind==='WAKALA'&&(typeof observed!=='string'||!/^\d{1,19}$/.test(observed)))throw new SampleProviderError();
      return {sandbox:true,source:'SUREPESA_SANDBOX',accountId:row.id,provider:row.provider,
        sampleRef:row.sample_ref,verification:'SAMPLE_VERIFIED',verifiedAt:row.verified_at,
        ...(kind==='WAKALA' && row.sample_ref===`SAMPLE-${agencyDirectory[row.provider][0]}`
          ? {agencyIdentity:agencyIdentity(row.provider)} : {}),
        observedAt,sampleServices:kind==='WAKALA'&&['NBC','CRDB','NMB'].includes(row.provider)?['CASH_IN','CASH_OUT','SEND','ELECTRICITY','SCHOOL','BILL']:permissions(kind),
        // The ledger value is our sample engine, never a claimed carrier balance.
        sandboxFloatMinor:kind==='WAKALA'?observed:null,currency:'TZS',
        upstream:{available:false,balanceMinor:null,history:null,tariffs:null,commissions:null},
        notice:'No external provider account, balance, tariff, or history has been verified.'};
    },
    transactionStatus(kind,row,now){
      if(!row||!uuidPattern.test(row.id)||!supported(kind,row.provider))throw new SampleProviderError();
      let phase;
      if(kind==='WAKALA'){
        phase=({AWAITING_PROVIDER:'PENDING',AWAITING_CASH_HANDOVER:'CASH_HANDOVER_REQUIRED',
          SIMULATED_COMPLETED:'SAMPLE_COMPLETED',SIMULATED_FAILED:'SAMPLE_FAILED'})[row.state];
      }else{
        phase=({CREATED:'PENDING',AWAITING_PROVIDER:'PENDING',
          SIMULATED_CONFIRMED:'SAMPLE_CONFIRMED',SIMULATED_FAILED:'SAMPLE_FAILED'})[row.state];
        if(phase==='PENDING'&&new Date(row.expires_at)<=now)phase='EXPIRED';
        if(row.state==='SIMULATED_CONFIRMED'){
          if(row.financial_outcome==='SIMULATED_SETTLED')phase='SAMPLE_SETTLED';
          if(row.financial_outcome==='SIMULATED_REFUNDED')phase='SAMPLE_REFUNDED';
        }
      }
      if(!phase)throw new SampleProviderError();
      return {sandbox:true,source:'SUREPESA_SANDBOX',recordId:row.id,provider:row.provider,
        phase,recordedState:row.state,amountMinor:row.amount_minor,currency:'TZS',
        externalProviderStatus:'NOT_CONNECTED',actualPaymentConfirmed:false,observedAt:now.toISOString()};
    },
  });
}
