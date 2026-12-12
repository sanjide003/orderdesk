// Web Bluetooth ESC/POS thermal printing with clean fallback to Thermal PDF preview

interface BluetoothDeviceLike {
  name?: string;
  id?: string;
  gatt?: {
    connected?: boolean;
    connect: () => Promise<{
      getPrimaryServices: () => Promise<
        Array<{
          getCharacteristics: () => Promise<
            Array<{
              properties?: { write?: boolean; writeWithoutResponse?: boolean };
              writeValue: (val: BufferSource) => Promise<void>;
              writeValueWithoutResponse?: (val: BufferSource) => Promise<void>;
            }>
          >;
        }>
      >;
    }>;
  };
}

let cachedBleDevice: BluetoothDeviceLike | null = null;

export function isWebBluetoothAvailable(): boolean {
  return typeof navigator !== 'undefined' && 'bluetooth' in navigator;
}

export async function connectBluetoothThermalPrinter(): Promise<{
  name: string;
  id: string;
} | null> {
  if (!isWebBluetoothAvailable()) return null;
  const nav = navigator as unknown as {
    bluetooth: {
      requestDevice: (opts: {
        acceptAllDevices?: boolean;
        optionalServices?: string[];
      }) => Promise<BluetoothDeviceLike>;
    };
  };
  const dev = await nav.bluetooth.requestDevice({
    acceptAllDevices: true,
    optionalServices: [
      '000018f0-0000-1000-8000-00805f9b34fb',
      '49535343-fe7d-4ae5-8fa9-9fafd205e455',
      'e7810a71-73ae-499d-8c15-faa9aef0c3f2',
    ],
  });
  cachedBleDevice = dev;
  return { name: dev.name || 'Bluetooth Thermal Printer', id: dev.id || '' };
}

export async function sendEscPosViaBluetooth(bytes: Uint8Array): Promise<boolean> {
  if (!cachedBleDevice?.gatt) return false;
  try {
    const server = await cachedBleDevice.gatt.connect();
    const services = await server.getPrimaryServices();
    for (const svc of services) {
      const chars = await svc.getCharacteristics();
      for (const ch of chars) {
        if (ch.properties?.writeWithoutResponse || ch.properties?.write) {
          const chunkSize = 180;
          for (let offset = 0; offset < bytes.length; offset += chunkSize) {
            const chunk = bytes.slice(offset, offset + chunkSize);
            if (ch.writeValueWithoutResponse && ch.properties?.writeWithoutResponse) {
              await ch.writeValueWithoutResponse(chunk);
            } else {
              await ch.writeValue(chunk);
            }
          }
          return true;
        }
      }
    }
    return false;
  } catch {
    return false;
  }
}
