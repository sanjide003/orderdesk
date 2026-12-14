import React, { useState } from 'react';
import { Download, Lock, LogIn, Mail, PlayCircle, Smartphone } from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import { AppStrings } from '../services/appStrings';
import { isNativeCapacitorApp, resolveApkDownloadUrl } from '../types/models';

export const LoginScreen: React.FC = () => {
  const { signInFirebase, enterDemoWorkspace, profile, showToast } = useDataStore();
  const s = new AppStrings(profile.appLanguage);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [loading, setLoading] = useState(false);
  const apkUrl = resolveApkDownloadUrl(profile);
  const showApkDownload = !isNativeCapacitorApp() && Boolean(apkUrl);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!email.trim() || !password) {
      showToast('Enter email and password', true);
      return;
    }
    setLoading(true);
    try {
      await signInFirebase(email, password);
    } catch (err: unknown) {
      showToast(err instanceof Error ? err.message : 'Sign-in failed', true);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="flex min-h-screen items-center justify-center bg-[#F4F7F6] p-4">
      <div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-7 shadow-sm">
        <div className="mb-6 flex flex-col items-center text-center">
          <img
            src={`${import.meta.env.BASE_URL}favicon.png`}
            alt="OrderDesk"
            className="mb-3 h-14 w-14 rounded-xl border border-slate-200 object-contain p-1"
          />
          <h1 className="text-xl font-extrabold text-slate-900">{s.t('app_title')}</h1>
          <p className="mt-1 text-xs text-slate-500">{s.t('login_subtitle')}</p>
        </div>

        <form onSubmit={handleSubmit} className="space-y-3.5">
          <div>
            <label className="mb-1 block text-xs font-semibold text-slate-700">{s.t('email')}</label>
            <div className="relative">
              <Mail className="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400" />
              <input
                type="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                placeholder="owner@company.com"
                className="od-input pl-9"
              />
            </div>
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold text-slate-700">{s.t('password')}</label>
            <div className="relative">
              <Lock className="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400" />
              <input
                type="password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••"
                className="od-input pl-9"
              />
            </div>
          </div>
          <button
            type="submit"
            disabled={loading}
            className="od-primary-bg flex w-full items-center justify-center gap-2 rounded-lg py-2.5 text-xs font-bold text-white shadow-sm hover:opacity-95 disabled:opacity-50"
          >
            <LogIn className="h-4 w-4" />
            {loading ? 'Signing in...' : s.t('sign_in')}
          </button>
        </form>

        <div className="my-5 flex items-center gap-3 text-[11px] text-slate-400">
          <div className="h-px flex-1 bg-slate-200" />
          <span>OR</span>
          <div className="h-px flex-1 bg-slate-200" />
        </div>

        <button
          type="button"
          onClick={enterDemoWorkspace}
          className="flex w-full items-center justify-center gap-2 rounded-lg border border-teal-600/30 bg-teal-50/70 py-2.5 text-xs font-bold text-teal-800 hover:bg-teal-100/70"
        >
          <PlayCircle className="h-4 w-4" />
          Open Local Workspace (Instant Preview / Offline Mode)
        </button>

        {showApkDownload && (
          <a
            href={apkUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="mt-2.5 flex w-full items-center justify-center gap-2 rounded-lg border border-slate-200 bg-slate-50 py-2 text-xs font-bold text-slate-700 hover:bg-slate-100"
          >
            <Smartphone className="h-3.5 w-3.5 text-teal-700" />
            <span>Download Android App (.apk)</span>
            <Download className="h-3.5 w-3.5 text-slate-500" />
          </a>
        )}

        <p className="mt-3 text-center text-[11px] text-slate-400">
          Cloud mode syncs live with Firebase Auth &amp; Firestore; Local mode saves directly in your browser.
        </p>
      </div>
    </div>
  );
};
