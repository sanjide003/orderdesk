import 'dart:io' show Platform;
import 'dart:typed_data';
import 'package:flutter/services.dart';

class BluetoothPrinterDevice {
  final String name;
  final String address;

  const BluetoothPrinterDevice({
    required this.name,
    required this.address,
  });
}

const MethodChannel _printerChannel =
    MethodChannel('com.wapp.orderdesk/thermal_printer');

bool get supportsDirectBluetoothThermal => Platform.isAndroid;

Future<List<BluetoothPrinterDevice>> getBondedPrintersPlatform() async {
  if (!Platform.isAndroid) return const [];
  try {
    final res = await _printerChannel.invokeListMethod<dynamic>('getBondedPrinters');
    if (res == null) return const [];
    final devices = <BluetoothPrinterDevice>[];
    for (final row in res) {
      if (row is Map) {
        final name = (row['name'] ?? '').toString().trim();
        final address = (row['address'] ?? '').toString().trim();
        if (address.isNotEmpty) {
          devices.add(BluetoothPrinterDevice(
            name: name.isEmpty ? address : name,
            address: address,
          ));
        }
      }
    }
    return devices;
  } catch (_) {
    return const [];
  }
}

Future<bool> printRawEscPosPlatform({
  required String address,
  required List<int> bytes,
}) async {
  if (!Platform.isAndroid || address.trim().isEmpty || bytes.isEmpty) {
    return false;
  }
  try {
    final ok = await _printerChannel.invokeMethod<bool>(
      'printRawBytes',
      <String, dynamic>{
        'address': address.trim(),
        'bytes': Uint8List.fromList(bytes),
      },
    );
    return ok == true;
  } catch (_) {
    return false;
  }
}
