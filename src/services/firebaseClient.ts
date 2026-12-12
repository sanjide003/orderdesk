import { initializeApp, deleteApp, getApps, FirebaseApp } from 'firebase/app';
import { getAuth, createUserWithEmailAndPassword, signOut } from 'firebase/auth';
import { getFirestore } from 'firebase/firestore';

export const FIREBASE_CONFIG = {
  apiKey: import.meta.env.VITE_FIREBASE_API_KEY || 'AIzaSyB1kRoi4e2zgFnJ8GSdoHYDCg6plsiSX1Q',
  authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN || 'order-desk-wapp.firebaseapp.com',
  projectId: import.meta.env.VITE_FIREBASE_PROJECT_ID || 'order-desk-wapp',
  storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET || 'order-desk-wapp.firebasestorage.app',
  messagingSenderId: import.meta.env.VITE_FIREBASE_MESSAGING_SENDER_ID || '740400697832',
  appId: import.meta.env.VITE_FIREBASE_APP_ID || '1:740400697832:web:50cd3ddc04caf6e859945d',
  measurementId: import.meta.env.VITE_FIREBASE_MEASUREMENT_ID || 'G-DZ4K6VB1RN',
};

const app: FirebaseApp = getApps().length ? getApps()[0] : initializeApp(FIREBASE_CONFIG);
export const auth = getAuth(app);
export const db = getFirestore(app);

export async function provisionStaffFirebaseLogin(email: string, password: string): Promise<void> {
  const tempName = `StaffProvisioner_${Date.now()}`;
  const tempApp = initializeApp(FIREBASE_CONFIG, tempName);
  try {
    const tempAuth = getAuth(tempApp);
    await createUserWithEmailAndPassword(tempAuth, email.trim(), password);
    await signOut(tempAuth);
  } finally {
    await deleteApp(tempApp).catch(() => undefined);
  }
}
