import QRCode from 'qrcode';
import { BusinessProfile, buildProfileUpiUri, toImageDataUrl } from '../types/models';

export async function fileToResizedDataUrl(
  file: File,
  maxDim: number = 700,
  preservePngAlpha: boolean = true,
): Promise<string> {
  const dataUrl = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result || ''));
    reader.onerror = () => reject(new Error('Failed to read image file'));
    reader.readAsDataURL(file);
  });

  const img = await loadHtmlImage(dataUrl);
  const scale = Math.min(1, maxDim / Math.max(img.width, img.height, 1));
  const targetW = Math.max(1, Math.round(img.width * scale));
  const targetH = Math.max(1, Math.round(img.height * scale));
  const canvas = document.createElement('canvas');
  canvas.width = targetW;
  canvas.height = targetH;
  const ctx = canvas.getContext('2d')!;
  if (!preservePngAlpha) {
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(0, 0, targetW, targetH);
  } else {
    ctx.clearRect(0, 0, targetW, targetH);
  }
  ctx.drawImage(img, 0, 0, targetW, targetH);

  const isPng = file.type.includes('png') || dataUrl.startsWith('data:image/png');
  return isPng && preservePngAlpha
    ? canvas.toDataURL('image/png')
    : canvas.toDataURL('image/jpeg', 0.9);
}

export async function loadHtmlImage(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => resolve(img);
    img.onerror = (err) => reject(err);
    img.src = src;
  });
}

/**
 * Composites any transparent PNG/JPEG dataUrl onto an opaque pure white (#FFFFFF)
 * background at full color so jsPDF never turns transparent PNG alpha regions black.
 */
export async function flattenImageOnWhiteDataUrl(rawBase64OrUrl: string): Promise<{
  dataUrl: string;
  width: number;
  height: number;
} | null> {
  const src = toImageDataUrl(rawBase64OrUrl);
  if (!src) return null;
  try {
    const img = await loadHtmlImage(src);
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, img.width);
    canvas.height = Math.max(1, img.height);
    const ctx = canvas.getContext('2d')!;
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
    return {
      dataUrl: canvas.toDataURL('image/png'),
      width: canvas.width,
      height: canvas.height,
    };
  } catch {
    return null;
  }
}

export async function generateQrDataUrl(payload: string, size: number = 360): Promise<string> {
  if (!payload.trim()) return '';
  return QRCode.toDataURL(payload, {
    width: size,
    margin: 1,
    color: { dark: '#0F172A', light: '#FFFFFF' },
    errorCorrectionLevel: 'M',
  });
}

export async function buildCombinedPromoQrCardBlob(params: {
  profile: BusinessProfile;
  includeBrandLogo: boolean;
  includePaymentQr: boolean;
  upiAmount?: number | null;
  upiNote?: string;
  upiTrRef?: string;
}): Promise<Blob | null> {
  const { profile, includeBrandLogo, includePaymentQr } = params;
  const hasLogo = includeBrandLogo && Boolean(profile.logoBase64.trim());
  const hasCustomQr = Boolean(profile.paymentQrBase64.trim());
  const upiUri = profile.upiId.trim().includes('@')
    ? buildProfileUpiUri(profile, {
        amount: params.upiAmount,
        note: params.upiNote,
        trRef: params.upiTrRef,
      })
    : '';
  const hasQr = includePaymentQr && (hasCustomQr || Boolean(upiUri));
  if (!hasLogo && !hasQr) return null;

  const width = 900;
  const pad = 44;
  let height = pad * 2 + 90;
  if (hasLogo) height += 250;
  if (hasQr) height += 420;

  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext('2d')!;

  ctx.fillStyle = '#FFFFFF';
  ctx.fillRect(0, 0, width, height);

  // Subtle top accent bar
  ctx.fillStyle = '#0F766E';
  ctx.fillRect(0, 0, width, 16);

  let y = pad + 20;
  ctx.fillStyle = '#0F172A';
  ctx.font = 'bold 34px "Noto Sans", sans-serif';
  ctx.textAlign = 'center';
  ctx.fillText(profile.brandName || 'OrderDesk', width / 2, y);
  y += 32;
  if (profile.tagline) {
    ctx.fillStyle = '#475569';
    ctx.font = '20px "Noto Sans", sans-serif';
    ctx.fillText(profile.tagline, width / 2, y);
    y += 28;
  }

  if (hasLogo) {
    const logo = await flattenImageOnWhiteDataUrl(profile.logoBase64);
    if (logo) {
      const box = 210;
      const ratio = Math.min(box / logo.width, box / logo.height);
      const dw = logo.width * ratio;
      const dh = logo.height * ratio;
      const img = await loadHtmlImage(logo.dataUrl);
      ctx.drawImage(img, (width - dw) / 2, y + 10, dw, dh);
      y += box + 28;
    }
  }

  if (hasQr) {
    ctx.fillStyle = '#0F172A';
    ctx.font = 'bold 22px "Noto Sans", sans-serif';
    ctx.fillText(profile.paymentBankLabel || 'SCAN TO PAY VIA UPI', width / 2, y + 14);
    y += 32;
    const qrSrc = hasCustomQr ? profile.paymentQrBase64 : await generateQrDataUrl(upiUri, 340);
    const flatQr = await flattenImageOnWhiteDataUrl(qrSrc);
    if (flatQr) {
      const img = await loadHtmlImage(flatQr.dataUrl);
      const qSize = 310;
      ctx.drawImage(img, (width - qSize) / 2, y, qSize, qSize);
      y += qSize + 28;
    }
    if (profile.upiId.trim()) {
      ctx.fillStyle = '#334155';
      ctx.font = 'bold 20px "Noto Sans", sans-serif';
      ctx.fillText(`UPI ID: ${profile.upiId.trim()}`, width / 2, y);
    }
  }

  return new Promise((resolve) => canvas.toBlob((b) => resolve(b), 'image/png'));
}
