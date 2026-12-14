/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_BASE_PATH?: string;
  readonly VITE_GITHUB_REPO?: string;
  readonly VITE_APK_DOWNLOAD_URL?: string;
  readonly VITE_APP_VERSION?: string;
  readonly VITE_APP_BUILD_NUMBER?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}
