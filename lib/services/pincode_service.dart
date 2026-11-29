import 'dart:convert';
import 'package:http/http.dart' as http;

class PincodeLookupResult {
  final String pincode;
  final String district;
  final String state;
  final String stateCode;
  final String postOfficeName;
  final bool fromApi;

  const PincodeLookupResult({
    required this.pincode,
    required this.district,
    required this.state,
    required this.stateCode,
    this.postOfficeName = '',
    this.fromApi = false,
  });
}

class PincodeService {
  static final Map<String, PincodeLookupResult> _cache = {};

  static const Map<String, String> _stateToGstCode = {
    'jammu and kashmir': '01',
    'jammu & kashmir': '01',
    'himachal pradesh': '02',
    'punjab': '03',
    'chandigarh': '04',
    'uttarakhand': '05',
    'uttaranchal': '05',
    'haryana': '06',
    'delhi': '07',
    'nct of delhi': '07',
    'new delhi': '07',
    'rajasthan': '08',
    'uttar pradesh': '09',
    'bihar': '10',
    'sikkim': '11',
    'arunachal pradesh': '12',
    'nagaland': '13',
    'manipur': '14',
    'mizoram': '15',
    'tripura': '16',
    'meghalaya': '17',
    'assam': '18',
    'west bengal': '19',
    'jharkhand': '20',
    'odisha': '21',
    'orissa': '21',
    'chhattisgarh': '22',
    'madhya pradesh': '23',
    'gujarat': '24',
    'daman and diu': '26',
    'dadra and nagar haveli': '26',
    'dadra and nagar haveli and daman and diu': '26',
    'maharashtra': '27',
    'karnataka': '29',
    'goa': '30',
    'lakshadweep': '31',
    'kerala': '32',
    'tamil nadu': '33',
    'tamilnadu': '33',
    'puducherry': '34',
    'pondicherry': '34',
    'andaman and nicobar islands': '35',
    'andaman & nicobar islands': '35',
    'telangana': '36',
    'andhra pradesh': '37',
    'ladakh': '38',
  };

  static String? stateCodeForState(String rawState) {
    final norm = rawState.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (norm.isEmpty) return null;
    if (_stateToGstCode.containsKey(norm)) return _stateToGstCode[norm];
    for (final entry in _stateToGstCode.entries) {
      if (norm.contains(entry.key) || entry.key.contains(norm)) {
        return entry.value;
      }
    }
    return null;
  }

  static PincodeLookupResult? offlineFallbackForPincode(String rawPincode) {
    final pin = rawPincode.replaceAll(RegExp(r'[^0-9]'), '');
    if (pin.length != 6) return null;
    final p2 = int.tryParse(pin.substring(0, 2));
    if (p2 == null) return null;

    String? state;
    if (p2 == 11) {
      state = 'Delhi';
    } else if (p2 == 12 || p2 == 13) {
      state = 'Haryana';
    } else if (p2 >= 14 && p2 <= 15) {
      state = 'Punjab';
    } else if (p2 == 16) {
      state = 'Chandigarh';
    } else if (p2 == 17) {
      state = 'Himachal Pradesh';
    } else if (p2 == 18 || p2 == 19) {
      state = 'Jammu and Kashmir';
    } else if (p2 >= 20 && p2 <= 28) {
      state = (p2 == 24 || p2 == 26) ? 'Uttar Pradesh' : 'Uttar Pradesh';
    } else if (p2 >= 30 && p2 <= 34) {
      state = 'Rajasthan';
    } else if (p2 >= 36 && p2 <= 39) {
      state = 'Gujarat';
    } else if (p2 == 40 && pin.startsWith('403')) {
      state = 'Goa';
    } else if (p2 >= 40 && p2 <= 44) {
      state = 'Maharashtra';
    } else if (p2 >= 45 && p2 <= 48) {
      state = 'Madhya Pradesh';
    } else if (p2 == 49) {
      state = 'Chhattisgarh';
    } else if (p2 == 50) {
      state = 'Telangana';
    } else if (p2 >= 51 && p2 <= 53) {
      state = 'Andhra Pradesh';
    } else if (p2 >= 56 && p2 <= 59) {
      state = 'Karnataka';
    } else if (p2 >= 60 && p2 <= 64) {
      state = 'Tamil Nadu';
    } else if (p2 >= 67 && p2 <= 69) {
      state = pin.startsWith('68255') ? 'Lakshadweep' : 'Kerala';
    } else if (p2 >= 70 && p2 <= 74) {
      state = pin.startsWith('737')
          ? 'Sikkim'
          : (pin.startsWith('744') ? 'Andaman and Nicobar Islands' : 'West Bengal');
    } else if (p2 >= 75 && p2 <= 77) {
      state = 'Odisha';
    } else if (p2 == 78) {
      state = 'Assam';
    } else if (p2 >= 80 && p2 <= 85) {
      state = p2 >= 81 && p2 <= 83 ? 'Jharkhand' : 'Bihar';
    }

    if (state == null) return null;
    return PincodeLookupResult(
      pincode: pin,
      district: '',
      state: state,
      stateCode: stateCodeForState(state) ?? '',
      fromApi: false,
    );
  }

  /// Queries India Post Pincode API (`api.postalpincode.in`) for 6-digit Indian pincodes,
  /// falling back gracefully to offline 2-digit prefix state detection if unreachable.
  static Future<PincodeLookupResult?> lookup(String rawPincode) async {
    final pin = rawPincode.replaceAll(RegExp(r'[^0-9]'), '');
    if (pin.length != 6) return null;
    if (_cache.containsKey(pin)) return _cache[pin];

    try {
      final res = await http
          .get(Uri.parse('https://api.postalpincode.in/pincode/$pin'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty) {
          final first = decoded.first;
          if (first is Map &&
              first['Status'] == 'Success' &&
              first['PostOffice'] is List &&
              (first['PostOffice'] as List).isNotEmpty) {
            final po = (first['PostOffice'] as List).first as Map;
            final state = (po['State'] ?? '').toString().trim();
            final district = (po['District'] ?? '').toString().trim();
            final name = (po['Name'] ?? '').toString().trim();
            if (state.isNotEmpty) {
              final result = PincodeLookupResult(
                pincode: pin,
                district: district,
                state: state,
                stateCode: stateCodeForState(state) ?? '',
                postOfficeName: name,
                fromApi: true,
              );
              _cache[pin] = result;
              return result;
            }
          }
        }
      }
    } catch (_) {
      // Fallback below
    }

    return offlineFallbackForPincode(pin);
  }

  /// Automatically verifies Intra-State (false) vs Inter-State (true) by comparing
  /// seller state/code/pincode with customer state/pincode. Returns null if insufficient info.
  static bool? verifyInterStateSupply({
    required String businessState,
    required String businessStateCode,
    required String businessPincode,
    required String customerState,
    required String customerPincode,
  }) {
    String? bizCode = businessStateCode.trim().isNotEmpty
        ? businessStateCode.trim().padLeft(2, '0')
        : stateCodeForState(businessState);
    if ((bizCode == null || bizCode.isEmpty) && businessPincode.trim().length == 6) {
      bizCode = offlineFallbackForPincode(businessPincode)?.stateCode;
    }

    String? custCode = stateCodeForState(customerState);
    if ((custCode == null || custCode.isEmpty) && customerPincode.trim().length == 6) {
      custCode = offlineFallbackForPincode(customerPincode)?.stateCode;
    }

    if (bizCode != null &&
        bizCode.isNotEmpty &&
        custCode != null &&
        custCode.isNotEmpty) {
      return bizCode != custCode;
    }

    final bState = businessState.trim().toLowerCase();
    final cState = customerState.trim().toLowerCase();
    if (bState.isNotEmpty && cState.isNotEmpty) {
      return bState != cState;
    }
    return null;
  }
}
