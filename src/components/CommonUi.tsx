import React, { useEffect, useRef, useState } from 'react';
import {
  AlertTriangle,
  Camera,
  CheckCircle2,
  Download,
  Printer,
  QrCode,
  RefreshCw,
  X,
} from 'lucide-react';
import {
  APP_BUILD_NUMBER,
  APP_VERSION,
  AppUpdateCheckResult,
  BusinessProfile,
  buildProfileUpiUri,
  checkLatestAppRelease,
  resolveApkDownloadUrl,
} from '../types/models';
import { generateQrDataUrl } from '../services/brandMediaService';
import { GeneratedPdfResult } from '../services/pdfDocumentService';
import {
  generateUpiRef,
  isValidUtr,
  normalizeUtr,
  verifyViaGatewayProxy,
} from '../services/upiVerificationService';

export const ToastBanner: React.FC<{
  toast: { message: string; isError: boolean } | null;
}> = ({ toast }) => {
  if (!toast) return null;
  return (
    <div
      className={`fixed bottom-4 right-4 z-[90] flex items-center gap-2 rounded-lg px-4 py-2.5 text-xs font-semibold text-white shadow-lg transition-all ${
        toast.isError ? 'bg-red-600' : 'bg-slate-900'
      }`}
    >
      {toast.isError ? <AlertTriangle className="h-4 w-4 shrink-0" /> : <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-400" />}
      <span>{toast.message}</span>
    </div>
  );
};

export const Modal: React.FC<{
  open: boolean;
  onClose: () => void;
  title: string;
  subtitle?: string;
  maxWidth?: string;
  children: React.ReactNode;
}> = ({ open, onClose, title, subtitle, maxWidth = 'max-w-2xl', children }) => {
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [open, onClose]);

  if (!open) return null;
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/50 p-3 backdrop-blur-[1px]"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        className={`flex max-h-[92vh] w-full ${maxWidth} flex-col overflow-hidden rounded-xl border border-slate-200 bg-white shadow-2xl`}
      >
        <div className="flex items-center justify-between border-b border-slate-200 px-4 py-3">
          <div>
            <h3 className="text-sm font-bold text-slate-900">{title}</h3>
            {subtitle && <p className="text-[11px] text-slate-500">{subtitle}</p>}
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-lg p-1.5 text-slate-400 hover:bg-slate-100 hover:text-slate-700"
          >
            <X className="h-4 w-4" />
          </button>
        </div>
        <div className="overflow-y-auto p-4">{children}</div>
      </div>
    </div>
  );
};

export function useActionLock() {
  const lockRef = useRef<Set<string>>(new Set());
  const [busyKey, setBusyKey] = useState<string | null>(null);

  const runLocked = async <T,>(key: string, fn: () => Promise<T> | T): Promise<T | undefined> => {
    if (lockRef.current.has(key)) return undefined;
    lockRef.current.add(key);
    setBusyKey(key);
    try {
      return await fn();
    } finally {
      lockRef.current.delete(key);
      setBusyKey((cur) => (cur === key ? null : cur));
    }
  };

  return {
    busyKey,
    isBusy: (key?: string) => (key ? busyKey === key : lockRef.current.size > 0),
    runLocked,
  };
}

export const ConfirmDialog: React.FC<{
  open: boolean;
  title: string;
  message: string;
  confirmLabel?: string;
  danger?: boolean;
  onConfirm: () => void | Promise<void>;
  onCancel: () => void;
}> = ({ open, title, message, confirmLabel = 'Confirm', danger = false, onConfirm, onCancel }) => {
  const [busy, setBusy] = useState(false);
  const runningRef = useRef(false);

  useEffect(() => {
    if (!open) {
      runningRef.current = false;
      setBusy(false);
    }
  }, [open]);

  const handleConfirm = async () => {
    if (runningRef.current) return;
    runningRef.current = true;
    setBusy(true);
    try {
      await onConfirm();
      onCancel();
    } finally {
      runningRef.current = false;
      setBusy(false);
    }
  };

  return (
    <Modal open={open} onClose={busy ? () => undefined : onCancel} title={title} maxWidth="max-w-md">
      <p className="text-xs leading-relaxed text-slate-600">{message}</p>
      <div className="mt-4 flex justify-end gap-2">
        <button
          type="button"
          disabled={busy}
          onClick={onCancel}
          className="rounded-lg border border-slate-300 px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50 disabled:opacity-40"
        >
          Cancel
        </button>
        <button
          type="button"
          disabled={busy}
          onClick={handleConfirm}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-semibold text-white disabled:opacity-60 ${
            danger ? 'bg-red-600 hover:bg-red-700' : 'od-primary-bg hover:opacity-90'
          }`}
        >
          {busy ? 'Processing...' : confirmLabel}
        </button>
      </div>
    </Modal>
  );
};

export const PdfPreviewModal: React.FC<{
  pdf: GeneratedPdfResult | null;
  onClose: () => void;
}> = ({ pdf, onClose }) => {
  const iframeRef = useRef<HTMLIFrameElement | null>(null);
  if (!pdf) return null;

  const handleDownload = () => {
    const a = document.createElement('a');
    a.href = pdf.url;
    a.download = pdf.filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
  };

  const handlePrint = () => {
    try {
      iframeRef.current?.contentWindow?.focus();
      iframeRef.current?.contentWindow?.print();
    } catch {
      handleDownload();
    }
  };

  return (
    <Modal open={Boolean(pdf)} onClose={onClose} title={pdf.filename} maxWidth="max-w-4xl">
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <span className="text-xs text-slate-500">PDF Document Ready</span>
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={handlePrint}
            className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50"
          >
            <Printer className="h-3.5 w-3.5" /> Print
          </button>
          <button
            type="button"
            onClick={handleDownload}
            className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-semibold text-white hover:opacity-90"
          >
            <Download className="h-3.5 w-3.5" /> Download PDF
          </button>
        </div>
      </div>
      <div className="h-[70vh] w-full overflow-hidden rounded-lg border border-slate-200 bg-slate-100">
        <iframe ref={iframeRef} src={pdf.url} title={pdf.filename} className="h-full w-full" />
      </div>
    </Modal>
  );
};

export const BarcodeScannerModal: React.FC<{
  open: boolean;
  onClose: () => void;
  onDetected: (code: string) => void;
}> = ({ open, onClose, onDetected }) => {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const [manualCode, setManualCode] = useState('');
  const [camError, setCamError] = useState('');

  useEffect(() => {
    if (!open) return;
    let stream: MediaStream | null = null;
    let rafId = 0;
    let cancelled = false;

    const startCam = async () => {
      try {
        if (!navigator.mediaDevices?.getUserMedia) {
          setCamError('Camera not supported in this browser — enter barcode manually or scan with USB scanner.');
          return;
        }
        stream = await navigator.mediaDevices.getUserMedia({
          video: { facingMode: 'environment' },
        });
        if (cancelled) {
          stream.getTracks().forEach((t) => t.stop());
          return;
        }
        if (videoRef.current) {
          videoRef.current.srcObject = stream;
          await videoRef.current.play().catch(() => undefined);
        }
        const BD = (window as unknown as {
          BarcodeDetector?: new (opts?: { formats?: string[] }) => {
            detect: (src: HTMLVideoElement) => Promise<Array<{ rawValue?: string }>>;
          };
        }).BarcodeDetector;
        if (!BD) {
          setCamError('Live camera BarcodeDetector unavailable in this browser — use USB/manual barcode input below.');
          return;
        }
        const detector = new BD({
          formats: ['ean_13', 'ean_8', 'code_128', 'code_39', 'qr_code', 'upc_a'],
        });
        const tick = async () => {
          if (cancelled || !videoRef.current) return;
          try {
            if (videoRef.current.readyState >= 2) {
              const codes = await detector.detect(videoRef.current);
              const val = codes[0]?.rawValue?.trim();
              if (val) {
                onDetected(val);
                onClose();
                return;
              }
            }
          } catch {
            // ignore frame detection error
          }
          rafId = requestAnimationFrame(tick);
        };
        rafId = requestAnimationFrame(tick);
      } catch {
        setCamError('Camera permission denied or unavailable — use USB/manual barcode entry below.');
      }
    };
    startCam();

    return () => {
      cancelled = true;
      if (rafId) cancelAnimationFrame(rafId);
      if (stream) stream.getTracks().forEach((t) => t.stop());
    };
  }, [open, onClose, onDetected]);

  return (
    <Modal open={open} onClose={onClose} title="Scan Barcode / QR Code" maxWidth="max-w-md">
      <div className="space-y-3">
        <div className="relative overflow-hidden rounded-lg border border-slate-200 bg-slate-950">
          <video ref={videoRef} className="h-52 w-full object-cover" muted playsInline />
          <div className="pointer-events-none absolute inset-x-8 top-1/2 h-0.5 -translate-y-1/2 bg-emerald-400/80 shadow-[0_0_8px_#34d399]" />
        </div>
        {camError && (
          <div className="flex items-center gap-2 rounded-lg bg-amber-50 px-3 py-2 text-xs text-amber-800">
            <Camera className="h-4 w-4 shrink-0" />
            <span>{camError}</span>
          </div>
        )}
        <form
          onSubmit={(e) => {
            e.preventDefault();
            if (manualCode.trim()) {
              onDetected(manualCode.trim());
              setManualCode('');
              onClose();
            }
          }}
          className="flex gap-2"
        >
          <input
            type="text"
            value={manualCode}
            onChange={(e) => setManualCode(e.target.value)}
            placeholder="Scan with USB scanner or type barcode..."
            autoFocus
            className="od-input"
          />
          <button
            type="submit"
            className="od-primary-bg shrink-0 rounded-lg px-3.5 py-1.5 text-xs font-semibold text-white"
          >
            Apply
          </button>
        </form>
      </div>
    </Modal>
  );
};

export const UpiVerificationModal: React.FC<{
  open: boolean;
  onClose: () => void;
  profile: BusinessProfile;
  docNumber: string;
  amount: number;
  initialUtr?: string;
  initialRef?: string;
  onVerified: (data: { refId: string; utr: string; verified: boolean }) => void;
}> = ({ open, onClose, profile, docNumber, amount, initialUtr = '', initialRef = '', onVerified }) => {
  const [refId] = useState(() => initialRef || generateUpiRef(docNumber));
  const [utr, setUtr] = useState(initialUtr);
  const [qrUrl, setQrUrl] = useState('');
  const [checking, setChecking] = useState(false);
  const [statusMsg, setStatusMsg] = useState('');

  useEffect(() => {
    if (!open) return;
    const uri = buildProfileUpiUri(profile, {
      amount,
      note: `Bill ${docNumber}`,
      trRef: refId,
    });
    if (uri) {
      generateQrDataUrl(uri, 260).then(setQrUrl).catch(() => undefined);
    }
  }, [open, profile, docNumber, amount, refId]);

  const handleGatewayCheck = async () => {
    setChecking(true);
    setStatusMsg('');
    const res = await verifyViaGatewayProxy({
      apiUrl: profile.upiGatewayUrl,
      merchantId: profile.upiMerchantId || profile.upiId,
      refId,
      expectedAmount: amount,
      utr,
    });
    setChecking(false);
    if (res.verified) {
      onVerified({ refId, utr: res.utr || normalizeUtr(utr), verified: true });
      onClose();
    } else {
      setStatusMsg(res.message || `Status: ${res.status}`);
    }
  };

  return (
    <Modal open={open} onClose={onClose} title="Dynamic UPI Payment & UTR Verification" maxWidth="max-w-md">
      <div className="space-y-3 text-center">
        <div className="rounded-lg bg-slate-50 p-3 text-xs">
          <div className="font-semibold text-slate-700">Payable Amount: ₹{amount.toFixed(2)}</div>
          <div className="mt-0.5 text-[11px] text-slate-500">Dynamic Ref (tr): {refId}</div>
          {profile.upiId && <div className="text-[11px] text-slate-500">UPI ID: {profile.upiId}</div>}
        </div>
        {qrUrl ? (
          <img src={qrUrl} alt="UPI QR" className="mx-auto h-48 w-48 rounded-lg border border-slate-200 p-2" />
        ) : (
          <div className="mx-auto flex h-32 w-48 flex-col items-center justify-center rounded-lg border border-dashed border-slate-300 text-xs text-slate-400">
            <QrCode className="mb-1 h-6 w-6" />
            Configure UPI ID in Settings
          </div>
        )}
        <div className="text-left">
          <label className="mb-1 block text-xs font-semibold text-slate-700">
            12-Digit Bank UTR / RRN Number
          </label>
          <input
            type="text"
            value={utr}
            onChange={(e) => setUtr(normalizeUtr(e.target.value))}
            placeholder="e.g. 432198765432"
            className="od-input font-mono"
          />
        </div>
        {statusMsg && <p className="text-xs font-medium text-amber-700">{statusMsg}</p>}
        <div className="flex flex-wrap justify-end gap-2 pt-1">
          {profile.upiGatewayUrl.trim() && (
            <button
              type="button"
              disabled={checking}
              onClick={handleGatewayCheck}
              className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50"
            >
              <RefreshCw className={`h-3.5 w-3.5 ${checking ? 'animate-spin' : ''}`} />
              Auto-Check Gateway
            </button>
          )}
          <button
            type="button"
            disabled={!isValidUtr(utr)}
            onClick={() => {
              onVerified({ refId, utr: normalizeUtr(utr), verified: true });
              onClose();
            }}
            className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-semibold text-white disabled:opacity-40"
          >
            Verify &amp; Mark Paid
          </button>
        </div>
      </div>
    </Modal>
  );
};

export const CompactHeader: React.FC<{
  title: string;
  subtitle?: string;
  actions?: React.ReactNode;
}> = ({ title, subtitle, actions }) => (
  <div className="mb-3 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2.5">
    <div>
      <h1 className="text-base font-bold text-slate-900">{title}</h1>
      {subtitle && <p className="text-[11px] text-slate-500">{subtitle}</p>}
    </div>
    {actions && <div className="flex flex-wrap items-center gap-2">{actions}</div>}
  </div>
);

export const KpiCard: React.FC<{
  label: string;
  value: string;
  sub?: string;
  tone?: 'teal' | 'amber' | 'blue' | 'emerald' | 'rose' | 'slate';
}> = ({ label, value, sub, tone = 'slate' }) => {
  const toneStyles: Record<string, string> = {
    teal: 'border-teal-200 bg-teal-50/40 text-teal-800',
    amber: 'border-amber-200 bg-amber-50/40 text-amber-800',
    blue: 'border-blue-200 bg-blue-50/40 text-blue-800',
    emerald: 'border-emerald-200 bg-emerald-50/40 text-emerald-800',
    rose: 'border-rose-200 bg-rose-50/40 text-rose-800',
    slate: 'border-slate-200 bg-white text-slate-800',
  };
  return (
    <div className={`rounded-xl border px-3.5 py-2.5 ${toneStyles[tone]}`}>
      <div className="text-[11px] font-medium text-slate-500">{label}</div>
      <div className="mt-0.5 text-lg font-extrabold tracking-tight">{value}</div>
      {sub && <div className="mt-0.5 text-[10px] text-slate-500">{sub}</div>}
    </div>
  );
};

export const StatusBadge: React.FC<{
  label: string;
  tone?: 'green' | 'amber' | 'red' | 'blue' | 'slate';
}> = ({ label, tone = 'slate' }) => {
  const cls: Record<string, string> = {
    green: 'bg-emerald-50 text-emerald-700 border-emerald-200',
    amber: 'bg-amber-50 text-amber-700 border-amber-200',
    red: 'bg-rose-50 text-rose-700 border-rose-200',
    blue: 'bg-blue-50 text-blue-700 border-blue-200',
    slate: 'bg-slate-100 text-slate-700 border-slate-200',
  };
  return (
    <span className={`inline-flex items-center rounded-md border px-2 py-0.5 text-[10px] font-bold ${cls[tone]}`}>
      {label}
    </span>
  );
};

export const AppVersionUpdateCard: React.FC<{
  profile: BusinessProfile;
  onNotify?: (message: string, isError?: boolean) => void;
}> = ({ profile, onNotify }) => {
  const [checking, setChecking] = useState(false);
  const [result, setResult] = useState<AppUpdateCheckResult | null>(null);
  const [errorMsg, setErrorMsg] = useState('');

  const handleCheck = async () => {
    setChecking(true);
    setErrorMsg('');
    try {
      const res = await checkLatestAppRelease(profile);
      setResult(res);
      if (res.hasUpdate) {
        onNotify?.(`Update Available: v${res.latestVersion} (Build ${res.latestBuild})`);
      } else {
        onNotify?.(`Latest Version Verified (v${res.latestVersion})`);
      }
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Could not check for updates';
      setErrorMsg(msg);
      onNotify?.('Could not check for updates', true);
    } finally {
      setChecking(false);
    }
  };

  const downloadUrl = result?.apkUrl || resolveApkDownloadUrl(profile);

  return (
    <div className="od-card flex flex-wrap items-center justify-between gap-3 p-4">
      <div className="min-w-0">
        <div className="flex flex-wrap items-center gap-2">
          <h2 className="text-xs font-bold uppercase tracking-wider text-slate-700">
            App Version &amp; Updates
          </h2>
          {result && (
            <StatusBadge
              label={
                result.hasUpdate
                  ? `Update Available: v${result.latestVersion}`
                  : `Latest Version Verified (v${result.latestVersion})`
              }
              tone={result.hasUpdate ? 'amber' : 'green'}
            />
          )}
        </div>
        <p className="mt-1 text-xs text-slate-500">
          Current Version: <span className="font-semibold text-slate-700">v{APP_VERSION} (Build {APP_BUILD_NUMBER})</span>
          {result && (
            <>
              {' · '}
              Latest Release: <span className="font-semibold text-slate-700">v{result.latestVersion} (Build {result.latestBuild})</span>
            </>
          )}
        </p>
        {errorMsg && <p className="mt-1 text-[11px] font-medium text-rose-600">{errorMsg}</p>}
      </div>
      <div className="flex flex-wrap items-center gap-2">
        <button
          type="button"
          disabled={checking}
          onClick={handleCheck}
          className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 hover:bg-slate-50 disabled:opacity-50"
        >
          <RefreshCw className={`h-3.5 w-3.5 ${checking ? 'animate-spin' : ''}`} />
          {checking ? 'Checking...' : 'Verify Latest Version'}
        </button>
        <a
          href={downloadUrl}
          target="_blank"
          rel="noopener noreferrer"
          className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-bold text-white hover:opacity-90"
        >
          <Download className="h-3.5 w-3.5" />
          {result?.hasUpdate ? 'Update & Install Now' : 'Download APK'}
        </a>
      </div>
    </div>
  );
};

