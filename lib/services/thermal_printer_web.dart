class BluetoothPrinterDevice {
  final String name;
  final String address;

  const BluetoothPrinterDevice({
    required this.name,
    required this.address,
  });
}

Future<List<BluetoothPrinterDevice>> getBondedPrintersPlatform() async =>
    const [];

Future<bool> printRawEscPosPlatform({
  required String address,
  required List<int> bytes,
}) async =>
    false;

bool get supportsDirectBluetoothThermal => false;
