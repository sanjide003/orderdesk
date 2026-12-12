export interface UpiVerifyResponse {
  verified: boolean;
  status: 'verified' | 'pending' | 'failed';
  utr: string;
  message: string;
}

export function generateUpiRef(docNumber: string, date: Date = new Date()): string {
  const cleanedDoc = docNumber.toUpperCase().replace(/[^A-Z0-9]/g, '');
  const d = `${String(date.getFullYear() % 100).padStart(2, '0')}${String(
    date.getMonth() + 1,
  ).padStart(2, '0')}${String(date.getDate()).padStart(2, '0')}`;
  const prefix = cleanedDoc || 'OD';
  const ref = `OD${d}${prefix}`;
  return ref.length > 35 ? ref.slice(0, 35) : ref;
}

export function normalizeUtr(raw: string): string {
  return raw.trim().toUpperCase().replace(/[^A-Z0-9]/g, '');
}

export function isValidUtr(raw: string): boolean {
  const norm = normalizeUtr(raw);
  return /^[0-9]{12}$/.test(norm) || /^[A-Z0-9]{12,22}$/.test(norm);
}

export async function verifyViaGatewayProxy(params: {
  apiUrl: string;
  merchantId: string;
  refId: string;
  expectedAmount: number;
  utr?: string;
}): Promise<UpiVerifyResponse> {
  const trimmedUrl = params.apiUrl.trim();
  if (!trimmedUrl) {
    return {
      verified: false,
      status: 'pending',
      utr: '',
      message: 'No gateway verification endpoint configured',
    };
  }
  try {
    const url = new URL(trimmedUrl);
    url.searchParams.set('ref', params.refId);
    if (params.merchantId.trim()) url.searchParams.set('merchantId', params.merchantId.trim());
    url.searchParams.set('amount', params.expectedAmount.toFixed(2));
    if (params.utr && params.utr.trim()) url.searchParams.set('utr', normalizeUtr(params.utr));

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 10000);
    const res = await fetch(url.toString(), {
      headers: { Accept: 'application/json' },
      signal: controller.signal,
    });
    clearTimeout(timer);
    if (!res.ok) {
      return { verified: false, status: 'pending', utr: '', message: `HTTP ${res.status}` };
    }
    const body = await res.json();
    if (body && typeof body === 'object') {
      const rawStatus = String(body.status ?? body.paymentStatus ?? '').toLowerCase();
      const paidFlag =
        body.verified === true ||
        body.paid === true ||
        ['verified', 'paid', 'success', 'captured'].includes(rawStatus);
      const returnedUtr = normalizeUtr(String(body.utr ?? body.rrn ?? params.utr ?? ''));
      const msg = String(body.message ?? '');
      if (paidFlag) {
        return { verified: true, status: 'verified', utr: returnedUtr, message: msg };
      }
      return {
        verified: false,
        status: rawStatus === 'failed' ? 'failed' : 'pending',
        utr: returnedUtr,
        message: msg,
      };
    }
    return { verified: false, status: 'pending', utr: '', message: 'Unexpected response format' };
  } catch (e: unknown) {
    return {
      verified: false,
      status: 'pending',
      utr: '',
      message: e instanceof Error ? e.message : String(e),
    };
  }
}
