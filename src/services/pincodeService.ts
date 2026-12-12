export interface PincodeLookupResult {
  pincode: string;
  district: string;
  state: string;
  stateCode: string;
  postOfficeName: string;
  fromApi: boolean;
}

const _cache = new Map<string, PincodeLookupResult>();

const STATE_TO_GST_CODE: Record<string, string> = {
  'jammu and kashmir': '01',
  'jammu & kashmir': '01',
  'himachal pradesh': '02',
  punjab: '03',
  chandigarh: '04',
  uttarakhand: '05',
  uttaranchal: '05',
  haryana: '06',
  delhi: '07',
  'nct of delhi': '07',
  'new delhi': '07',
  rajasthan: '08',
  'uttar pradesh': '09',
  bihar: '10',
  sikkim: '11',
  'arunachal pradesh': '12',
  nagaland: '13',
  manipur: '14',
  mizoram: '15',
  tripura: '16',
  meghalaya: '17',
  assam: '18',
  'west bengal': '19',
  jharkhand: '20',
  odisha: '21',
  orissa: '21',
  chhattisgarh: '22',
  'madhya pradesh': '23',
  gujarat: '24',
  'daman and diu': '26',
  'dadra and nagar haveli': '26',
  'dadra and nagar haveli and daman and diu': '26',
  maharashtra: '27',
  karnataka: '29',
  goa: '30',
  lakshadweep: '31',
  kerala: '32',
  'tamil nadu': '33',
  tamilnadu: '33',
  puducherry: '34',
  pondicherry: '34',
  'andaman and nicobar islands': '35',
  'andaman & nicobar islands': '35',
  telangana: '36',
  'andhra pradesh': '37',
  ladakh: '38',
};

export function stateCodeForState(rawState: string): string | null {
  const norm = rawState.trim().toLowerCase().replace(/\s+/g, ' ');
  if (!norm) return null;
  if (STATE_TO_GST_CODE[norm]) return STATE_TO_GST_CODE[norm];
  for (const [k, v] of Object.entries(STATE_TO_GST_CODE)) {
    if (norm.includes(k) || k.includes(norm)) return v;
  }
  return null;
}

export function offlineFallbackForPincode(rawPincode: string): PincodeLookupResult | null {
  const pin = rawPincode.replace(/[^0-9]/g, '');
  if (pin.length !== 6) return null;
  const p2 = Number(pin.slice(0, 2));
  if (Number.isNaN(p2)) return null;

  let state: string | null = null;
  if (p2 === 11) state = 'Delhi';
  else if (p2 === 12 || p2 === 13) state = 'Haryana';
  else if (p2 >= 14 && p2 <= 15) state = 'Punjab';
  else if (p2 === 16) state = 'Chandigarh';
  else if (p2 === 17) state = 'Himachal Pradesh';
  else if (p2 === 18 || p2 === 19) state = 'Jammu and Kashmir';
  else if (p2 >= 20 && p2 <= 28) state = 'Uttar Pradesh';
  else if (p2 >= 30 && p2 <= 34) state = 'Rajasthan';
  else if (p2 >= 36 && p2 <= 39) state = 'Gujarat';
  else if (p2 === 40 && pin.startsWith('403')) state = 'Goa';
  else if (p2 >= 40 && p2 <= 44) state = 'Maharashtra';
  else if (p2 >= 45 && p2 <= 48) state = 'Madhya Pradesh';
  else if (p2 === 49) state = 'Chhattisgarh';
  else if (p2 === 50) state = 'Telangana';
  else if (p2 >= 51 && p2 <= 53) state = 'Andhra Pradesh';
  else if (p2 >= 56 && p2 <= 59) state = 'Karnataka';
  else if (p2 >= 60 && p2 <= 64) state = 'Tamil Nadu';
  else if (p2 >= 67 && p2 <= 69) state = pin.startsWith('68255') ? 'Lakshadweep' : 'Kerala';
  else if (p2 >= 70 && p2 <= 74) {
    state = pin.startsWith('737')
      ? 'Sikkim'
      : pin.startsWith('744')
        ? 'Andaman and Nicobar Islands'
        : 'West Bengal';
  } else if (p2 >= 75 && p2 <= 77) state = 'Odisha';
  else if (p2 === 78) state = 'Assam';
  else if (p2 >= 80 && p2 <= 85) state = p2 >= 81 && p2 <= 83 ? 'Jharkhand' : 'Bihar';

  if (!state) return null;
  return {
    pincode: pin,
    district: '',
    state,
    stateCode: stateCodeForState(state) ?? '',
    postOfficeName: '',
    fromApi: false,
  };
}

export async function lookupPincode(rawPincode: string): Promise<PincodeLookupResult | null> {
  const pin = rawPincode.replace(/[^0-9]/g, '');
  if (pin.length !== 6) return null;
  if (_cache.has(pin)) return _cache.get(pin)!;

  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 6000);
    const res = await fetch(`https://api.postalpincode.in/pincode/${pin}`, {
      signal: controller.signal,
    });
    clearTimeout(timer);
    if (res.ok) {
      const decoded = await res.json();
      if (Array.isArray(decoded) && decoded.length > 0) {
        const first = decoded[0];
        if (first?.Status === 'Success' && Array.isArray(first?.PostOffice) && first.PostOffice.length > 0) {
          const po = first.PostOffice[0];
          const state = String(po.State || '').trim();
          const district = String(po.District || '').trim();
          const name = String(po.Name || '').trim();
          if (state) {
            const result: PincodeLookupResult = {
              pincode: pin,
              district,
              state,
              stateCode: stateCodeForState(state) ?? '',
              postOfficeName: name,
              fromApi: true,
            };
            _cache.set(pin, result);
            return result;
          }
        }
      }
    }
  } catch {
    // Fallback below
  }
  return offlineFallbackForPincode(pin);
}

export function verifyInterStateSupply(params: {
  businessState: string;
  businessStateCode: string;
  businessPincode: string;
  customerState: string;
  customerPincode: string;
}): boolean | null {
  let bizCode = params.businessStateCode.trim()
    ? params.businessStateCode.trim().padStart(2, '0')
    : stateCodeForState(params.businessState);
  if (!bizCode && params.businessPincode.trim().length === 6) {
    bizCode = offlineFallbackForPincode(params.businessPincode)?.stateCode ?? null;
  }

  let custCode = stateCodeForState(params.customerState);
  if (!custCode && params.customerPincode.trim().length === 6) {
    custCode = offlineFallbackForPincode(params.customerPincode)?.stateCode ?? null;
  }

  if (bizCode && custCode) return bizCode !== custCode;

  const bState = params.businessState.trim().toLowerCase();
  const cState = params.customerState.trim().toLowerCase();
  if (bState && cState) return bState !== cState;
  return null;
}
