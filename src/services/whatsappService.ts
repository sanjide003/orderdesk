import { BusinessProfile } from '../types/models';
import { buildCombinedPromoQrCardBlob } from './brandMediaService';

export function normalizeWhatsAppPhone(raw: string): string {
  const digits = raw.replace(/[^0-9]/g, '');
  if (!digits) return '';
  if (digits.length === 10) return `91${digits}`;
  if (digits.startsWith('0') && digits.length === 11) return `91${digits.slice(1)}`;
  return digits;
}

export function buildWhatsAppUrl(phone: string, text: string): string {
  const norm = normalizeWhatsAppPhone(phone);
  const encoded = encodeURIComponent(text);
  if (!norm) return `https://wa.me/?text=${encoded}`;
  return `https://wa.me/${norm}?text=${encoded}`;
}

export function triggerExternalLink(url: string) {
  const a = document.createElement('a');
  a.href = url;
  a.target = '_blank';
  a.rel = 'noopener noreferrer';
  document.body.appendChild(a);
  a.click();
  a.remove();
}

export function triggerBlobDownload(blob: Blob, filename: string) {
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 4000);
}

export async function copyTextToClipboard(text: string): Promise<boolean> {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    return false;
  }
}

export async function shareOrderWithMediaOnWeb(params: {
  phone: string;
  message: string;
  profile: BusinessProfile;
  includeBrandLogo: boolean;
  includePaymentQr: boolean;
  upiAmount?: number | null;
  upiNote?: string;
  upiTrRef?: string;
}): Promise<{ sharedCard: boolean; copied: boolean }> {
  const copied = await copyTextToClipboard(params.message);
  let sharedCard = false;

  const blob = await buildCombinedPromoQrCardBlob({
    profile: params.profile,
    includeBrandLogo: params.includeBrandLogo,
    includePaymentQr: params.includePaymentQr,
    upiAmount: params.upiAmount,
    upiNote: params.upiNote,
    upiTrRef: params.upiTrRef,
  });

  if (blob) {
    const file = new File([blob], 'orderdesk_brand_qr.png', { type: 'image/png' });
    const nav = navigator as Navigator & {
      canShare?: (data: ShareData) => boolean;
      share?: (data: ShareData) => Promise<void>;
    };
    if (nav.share && nav.canShare && nav.canShare({ files: [file] })) {
      try {
        await nav.share({
          files: [file],
          text: params.message,
          title: params.profile.brandName || 'OrderDesk',
        });
        sharedCard = true;
        return { sharedCard, copied };
      } catch {
        // User cancelled or Web Share blocked -> fallback to wa.me + card download
      }
    }
    triggerBlobDownload(blob, 'orderdesk_brand_qr.png');
    sharedCard = true;
  }

  triggerExternalLink(buildWhatsAppUrl(params.phone, params.message));
  return { sharedCard, copied };
}
