import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;
import 'package:file_picker/file_picker.dart';

class ExcelImportRow {
  final String name;
  final String phone;
  final String address;
  final String productName;
  final String packLabel;
  final int quantity;
  final double amount;
  final String status;
  final String notes;

  const ExcelImportRow({
    required this.name,
    required this.phone,
    this.address = '',
    this.productName = '',
    this.packLabel = '',
    this.quantity = 1,
    this.amount = 0,
    this.status = '',
    this.notes = '',
  });
}

class ExcelImportResult {
  final String fileName;
  final List<ExcelImportRow> rows;

  const ExcelImportResult({
    required this.fileName,
    required this.rows,
  });
}

class ExcelImportService {
  static Uint8List generateSampleWorkbookBytes() {
    final workbook = xl.Excel.createExcel();
    const sheetName = 'Customers_Import';
    if (workbook.sheets.containsKey('Sheet1')) {
      workbook.rename('Sheet1', sheetName);
    }
    final sheet = workbook[sheetName];

    sheet.appendRow([
      xl.TextCellValue('Customer Name'),
      xl.TextCellValue('WhatsApp Number'),
      xl.TextCellValue('Delivery Address'),
      xl.TextCellValue('Pincode'),
      xl.TextCellValue('Product'),
      xl.TextCellValue('Pack'),
      xl.TextCellValue('Qty'),
      xl.TextCellValue('Total'),
      xl.TextCellValue('Status'),
      xl.TextCellValue('Notes'),
    ]);

    sheet.appendRow([
      xl.TextCellValue('Arjun Menon'),
      xl.TextCellValue('9876543210'),
      xl.TextCellValue('MG Road, Ernakulam'),
      xl.TextCellValue('682016'),
      xl.TextCellValue('Tuna Pickle'),
      xl.TextCellValue('500g'),
      xl.IntCellValue(2),
      xl.IntCellValue(960),
      xl.TextCellValue('Paid'),
      xl.TextCellValue('Evening delivery preferred'),
    ]);

    sheet.appendRow([
      xl.TextCellValue('Fathima Beevi'),
      xl.TextCellValue('9847012345'),
      xl.TextCellValue('Beach Road, Kozhikode'),
      xl.TextCellValue('673001'),
      xl.TextCellValue('Tuna Pickle'),
      xl.TextCellValue('350g'),
      xl.IntCellValue(1),
      xl.IntCellValue(350),
      xl.TextCellValue('Payment Pending'),
      xl.TextCellValue('Call before delivery'),
    ]);

    final encoded = workbook.encode() ?? <int>[];
    return Uint8List.fromList(encoded);
  }

  static Future<bool> downloadSampleTemplate() async {
    final bytes = generateSampleWorkbookBytes();
    if (bytes.isEmpty) return false;
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save Sample Excel Template',
      fileName: 'orderdesk_customers_template.xlsx',
      bytes: bytes,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    return uri != null;
  }

  static Future<ExcelImportResult?> pickAndParseFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv'],
    );
    if (files.isEmpty) return null;

    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;

    final name = file.name;
    final lower = name.toLowerCase();
    final List<List<String>> table;
    if (lower.endsWith('.csv')) {
      table = _parseCsvBytes(bytes);
    } else {
      table = _parseXlsxBytes(bytes);
    }

    final rows = _mapTableToRows(table);
    return ExcelImportResult(fileName: name, rows: rows);
  }

  static List<List<String>> decodeXlsxBytes(Uint8List bytes) =>
      _parseXlsxBytes(bytes);

  static List<List<String>> _parseXlsxBytes(Uint8List bytes) {
    final workbook = xl.Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) return [];
    final sheetName = workbook.tables.keys.first;
    final sheet = workbook.tables[sheetName];
    if (sheet == null) return [];

    final table = <List<String>>[];
    for (final row in sheet.rows) {
      final parsedRow = row.map((cell) {
        final v = cell?.value;
        if (v == null) return '';
        return v.toString().trim();
      }).toList();
      if (parsedRow.any((c) => c.isNotEmpty)) {
        table.add(parsedRow);
      }
    }
    return table;
  }

  static List<List<String>> _parseCsvBytes(Uint8List bytes) {
    var content = utf8.decode(bytes, allowMalformed: true);
    if (content.startsWith('\uFEFF')) {
      content = content.substring(1);
    }
    final rows = <List<String>>[];
    final currentRow = <String>[];
    final currentCell = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < content.length; i++) {
      final ch = content[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < content.length && content[i + 1] == '"') {
            currentCell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentCell.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          currentRow.add(currentCell.toString().trim());
          currentCell.clear();
        } else if (ch == '\r' || ch == '\n') {
          if (ch == '\r' && i + 1 < content.length && content[i + 1] == '\n') {
            i++;
          }
          currentRow.add(currentCell.toString().trim());
          currentCell.clear();
          if (currentRow.any((c) => c.isNotEmpty)) {
            rows.add(List<String>.from(currentRow));
          }
          currentRow.clear();
        } else {
          currentCell.write(ch);
        }
      }
    }
    currentRow.add(currentCell.toString().trim());
    if (currentRow.any((c) => c.isNotEmpty)) {
      rows.add(List<String>.from(currentRow));
    }
    return rows;
  }

  static String _normHeader(String h) =>
      h.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static int _findCol(List<String> headers, List<String> candidates) {
    for (int i = 0; i < headers.length; i++) {
      final h = _normHeader(headers[i]);
      if (h.isEmpty) continue;
      for (final c in candidates) {
        if (h == c || h.contains(c)) return i;
      }
    }
    return -1;
  }

  static List<ExcelImportRow> _mapTableToRows(List<List<String>> table) {
    if (table.isEmpty) return [];

    final firstRow = table.first;
    final nameCol = _findCol(firstRow, ['customername', 'fullname', 'name']);
    final phoneCol = _findCol(
        firstRow, ['whatsapp', 'phone', 'mobile', 'contact', 'number', 'mob']);
    final addrCol = _findCol(
        firstRow, ['deliveryaddress', 'address', 'location', 'place']);
    final pinCol = _findCol(firstRow, ['pincode', 'pin', 'zipcode']);
    final prodCol = _findCol(firstRow, ['product', 'item', 'productname']);
    final packCol = _findCol(firstRow, ['pack', 'variant', 'size', 'weight']);
    final qtyCol = _findCol(firstRow, ['qty', 'quantity', 'count', 'nos']);
    final amtCol =
        _findCol(firstRow, ['total', 'amount', 'price', 'rate', 'paid']);
    final statusCol = _findCol(firstRow, ['status', 'stage', 'orderstatus']);
    final notesCol = _findCol(firstRow, ['notes', 'note', 'remark', 'comment']);

    final hasHeader = nameCol != -1 || phoneCol != -1 || addrCol != -1;
    final startIdx = hasHeader ? 1 : 0;

    final rows = <ExcelImportRow>[];
    for (int r = startIdx; r < table.length; r++) {
      final row = table[r];
      String at(int idx) => (idx >= 0 && idx < row.length) ? row[idx].trim() : '';

      String name;
      String phone;
      String address;

      if (hasHeader) {
        name = at(nameCol);
        phone = at(phoneCol);
        address = at(addrCol);
        final pin = at(pinCol);
        if (pin.isNotEmpty && !address.contains(pin)) {
          address = address.isEmpty ? pin : '$address - $pin';
        }
      } else {
        name = at(0);
        phone = at(1);
        address = at(2);
      }

      if (name.isEmpty && phone.isEmpty) continue;
      if (name.isEmpty) name = 'Customer';

      final qty = int.tryParse(at(qtyCol).replaceAll(RegExp(r'[^0-9]'), '')) ?? 1;
      final amt = double.tryParse(
              at(amtCol).replaceAll(RegExp(r'[^0-9.]'), '')) ??
          0;

      rows.add(ExcelImportRow(
        name: name,
        phone: phone,
        address: address,
        productName: at(prodCol),
        packLabel: at(packCol),
        quantity: qty > 0 ? qty : 1,
        amount: amt,
        status: at(statusCol),
        notes: at(notesCol),
      ));
    }
    return rows;
  }

  // -------------------- Product & Raw Material Bulk Import --------------------

  static Uint8List generateProductTemplateBytes() {
    final workbook = xl.Excel.createExcel();
    const sheetName = 'Products_Import';
    if (workbook.sheets.containsKey('Sheet1')) {
      workbook.rename('Sheet1', sheetName);
    }
    final sheet = workbook[sheetName];
    sheet.appendRow([
      xl.TextCellValue('Product Name'),
      xl.TextCellValue('Origin / Category'),
      xl.TextCellValue('HSN Code'),
      xl.TextCellValue('GST %'),
      xl.TextCellValue('Tax Inclusive (Yes/No)'),
      xl.TextCellValue('Pack Label'),
      xl.TextCellValue('MRP'),
      xl.TextCellValue('Retail Price'),
      xl.TextCellValue('Wholesale Price'),
      xl.TextCellValue('Distributor Price'),
      xl.TextCellValue('Wholesale Min Qty'),
      xl.TextCellValue('Delivery Charge'),
      xl.TextCellValue('Unit COGS'),
      xl.TextCellValue('Finished Stock'),
    ]);
    sheet.appendRow([
      xl.TextCellValue('Tuna Pickle'),
      xl.TextCellValue('Lakshadweep'),
      xl.TextCellValue('1604'),
      xl.DoubleCellValue(12),
      xl.TextCellValue('Yes'),
      xl.TextCellValue('350g'),
      xl.DoubleCellValue(420),
      xl.DoubleCellValue(350),
      xl.DoubleCellValue(290),
      xl.DoubleCellValue(260),
      xl.IntCellValue(10),
      xl.DoubleCellValue(0),
      xl.DoubleCellValue(190),
      xl.DoubleCellValue(25),
    ]);
    sheet.appendRow([
      xl.TextCellValue('Tuna Pickle'),
      xl.TextCellValue('Lakshadweep'),
      xl.TextCellValue('1604'),
      xl.DoubleCellValue(12),
      xl.TextCellValue('Yes'),
      xl.TextCellValue('500g'),
      xl.DoubleCellValue(550),
      xl.DoubleCellValue(480),
      xl.DoubleCellValue(400),
      xl.DoubleCellValue(360),
      xl.IntCellValue(5),
      xl.DoubleCellValue(0),
      xl.DoubleCellValue(260),
      xl.DoubleCellValue(18),
    ]);
    final encoded = workbook.encode() ?? <int>[];
    return Uint8List.fromList(encoded);
  }

  static Future<bool> downloadProductTemplate() async {
    final bytes = generateProductTemplateBytes();
    if (bytes.isEmpty) return false;
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save Product Excel Template',
      fileName: 'orderdesk_products_template.xlsx',
      bytes: bytes,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    return uri != null;
  }

  static Future<ProductExcelImportResult?> pickAndParseProductFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv'],
    );
    if (files.isEmpty) return null;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    final table = file.name.toLowerCase().endsWith('.csv')
        ? _parseCsvBytes(bytes)
        : _parseXlsxBytes(bytes);
    final rows = parseProductTable(table);
    return ProductExcelImportResult(fileName: file.name, rows: rows);
  }

  static List<ProductExcelImportRow> parseProductTable(List<List<String>> table) {
    if (table.isEmpty) return [];
    final h = table.first;
    final nameCol = _findCol(h, ['productname', 'product', 'itemname', 'name']);
    final originCol = _findCol(h, ['origin', 'category', 'brand']);
    final hsnCol = _findCol(h, ['hsncode', 'hsn']);
    final gstCol = _findCol(h, ['gstpercent', 'gst', 'taxrate']);
    final inclCol = _findCol(h, ['taxinclusive', 'gstinclusive', 'inclusive']);
    final packCol = _findCol(h, ['packlabel', 'pack', 'variant', 'size']);
    final mrpCol = _findCol(h, ['mrp', 'maxretailprice']);
    final retailRawCol = _findCol(h, ['retailprice', 'price', 'rate']);
    final retailCol = retailRawCol != -1 ? retailRawCol : mrpCol;
    final wholeCol = _findCol(h, ['wholesaleprice', 'wholesale']);
    final distCol = _findCol(h, ['distributorprice', 'distributor']);
    final moqCol = _findCol(h, ['wholesaleminqty', 'minqty', 'moq']);
    final delCol = _findCol(h, ['deliverycharge', 'delivery', 'shipping']);
    final cogsCol = _findCol(h, ['unitcogs', 'cogs', 'cost']);
    final stockCol = _findCol(h, ['finishedstock', 'stock', 'qty']);

    final startIdx = (nameCol != -1 || retailCol != -1) ? 1 : 0;
    final rows = <ProductExcelImportRow>[];

    double parseNum(String s, [double def = 0]) =>
        double.tryParse(s.replaceAll(RegExp(r'[^0-9.]'), '')) ?? def;

    for (int r = startIdx; r < table.length; r++) {
      final row = table[r];
      String at(int idx) => (idx >= 0 && idx < row.length) ? row[idx].trim() : '';
      final name = nameCol != -1 ? at(nameCol) : at(0);
      if (name.isEmpty) continue;

      final inclRaw = at(inclCol).toLowerCase();
      final gstIncl = inclRaw.isEmpty ||
          inclRaw.startsWith('y') ||
          inclRaw == 'true' ||
          inclRaw == '1';

      rows.add(ProductExcelImportRow(
        productName: name,
        origin: at(originCol),
        hsnCode: at(hsnCol),
        gstPercent: parseNum(at(gstCol)),
        gstInclusive: gstIncl,
        packLabel: at(packCol).isEmpty ? 'Standard' : at(packCol),
        mrp: mrpCol != -1 && mrpCol != retailCol ? parseNum(at(mrpCol)) : 0,
        retailPrice: parseNum(at(retailCol)),
        wholesalePrice: parseNum(at(wholeCol)),
        distributorPrice: parseNum(at(distCol)),
        wholesaleMinQty: parseNum(at(moqCol), 1).round().clamp(1, 99999),
        deliveryCharge: parseNum(at(delCol)),
        unitCogs: parseNum(at(cogsCol)),
        finishedStock: parseNum(at(stockCol)),
      ));
    }
    return rows;
  }

  static Uint8List generateRawMaterialTemplateBytes() {
    final workbook = xl.Excel.createExcel();
    const sheetName = 'Raw_Materials_Import';
    if (workbook.sheets.containsKey('Sheet1')) {
      workbook.rename('Sheet1', sheetName);
    }
    final sheet = workbook[sheetName];
    sheet.appendRow([
      xl.TextCellValue('Material Name'),
      xl.TextCellValue('SKU'),
      xl.TextCellValue('Unit (kg/g/litre/ml/pcs)'),
      xl.TextCellValue('Current Stock'),
      xl.TextCellValue('Min Stock Alert'),
      xl.TextCellValue('Avg Cost Per Unit'),
      xl.TextCellValue('HSN Code'),
      xl.TextCellValue('GST %'),
    ]);
    sheet.appendRow([
      xl.TextCellValue('Gingelly Oil'),
      xl.TextCellValue('RM-OIL-01'),
      xl.TextCellValue('litre'),
      xl.DoubleCellValue(25),
      xl.DoubleCellValue(8),
      xl.DoubleCellValue(240),
      xl.TextCellValue('1515'),
      xl.DoubleCellValue(5),
    ]);
    final encoded = workbook.encode() ?? <int>[];
    return Uint8List.fromList(encoded);
  }

  static Future<RawMaterialExcelImportResult?> pickAndParseRawMaterialFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv'],
    );
    if (files.isEmpty) return null;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    final table = file.name.toLowerCase().endsWith('.csv')
        ? _parseCsvBytes(bytes)
        : _parseXlsxBytes(bytes);
    final rows = parseRawMaterialTable(table);
    return RawMaterialExcelImportResult(fileName: file.name, rows: rows);
  }

  static List<RawMaterialExcelImportRow> parseRawMaterialTable(
      List<List<String>> table) {
    if (table.isEmpty) return [];
    final h = table.first;
    final nameCol = _findCol(h, ['materialname', 'rawmaterial', 'name', 'item']);
    final skuCol = _findCol(h, ['sku', 'code']);
    final unitCol = _findCol(h, ['unit', 'uom']);
    final stockCol = _findCol(h, ['currentstock', 'stock', 'qty']);
    final alertCol = _findCol(h, ['minstockalert', 'minalert', 'reorderlevel']);
    final costCol = _findCol(h, ['avgcost', 'weightedavgcost', 'cost', 'rate']);
    final hsnCol = _findCol(h, ['hsncode', 'hsn']);
    final gstCol = _findCol(h, ['gstpercent', 'gst']);

    final startIdx = (nameCol != -1 || unitCol != -1) ? 1 : 0;
    final rows = <RawMaterialExcelImportRow>[];

    double parseNum(String s, [double def = 0]) =>
        double.tryParse(s.replaceAll(RegExp(r'[^0-9.]'), '')) ?? def;

    for (int r = startIdx; r < table.length; r++) {
      final row = table[r];
      String at(int idx) => (idx >= 0 && idx < row.length) ? row[idx].trim() : '';
      final name = nameCol != -1 ? at(nameCol) : at(0);
      if (name.isEmpty) continue;
      rows.add(RawMaterialExcelImportRow(
        name: name,
        sku: at(skuCol),
        unit: at(unitCol).isEmpty ? 'kg' : at(unitCol).toLowerCase(),
        currentStock: parseNum(at(stockCol)),
        minStockAlert: parseNum(at(alertCol)),
        weightedAvgCost: parseNum(at(costCol)),
        hsnCode: at(hsnCol),
        gstPercent: parseNum(at(gstCol), 5),
      ));
    }
    return rows;
  }

  static Future<({String fileName, List<List<String>> table})?>
      pickAndParseGenericTable() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx'],
    );
    if (files.isEmpty) return null;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    final table = file.name.toLowerCase().endsWith('.csv')
        ? _parseCsvBytes(bytes)
        : _parseXlsxBytes(bytes);
    return (fileName: file.name, table: table);
  }
}

class ProductExcelImportRow {
  final String productName;
  final String origin;
  final String hsnCode;
  final double gstPercent;
  final bool gstInclusive;
  final String packLabel;
  final double mrp;
  final double retailPrice;
  final double wholesalePrice;
  final double distributorPrice;
  final int wholesaleMinQty;
  final double deliveryCharge;
  final double unitCogs;
  final double finishedStock;

  const ProductExcelImportRow({
    required this.productName,
    this.origin = '',
    this.hsnCode = '',
    this.gstPercent = 0,
    this.gstInclusive = true,
    required this.packLabel,
    this.mrp = 0,
    required this.retailPrice,
    this.wholesalePrice = 0,
    this.distributorPrice = 0,
    this.wholesaleMinQty = 1,
    this.deliveryCharge = 0,
    this.unitCogs = 0,
    this.finishedStock = 0,
  });
}

class ProductExcelImportResult {
  final String fileName;
  final List<ProductExcelImportRow> rows;

  const ProductExcelImportResult({
    required this.fileName,
    required this.rows,
  });
}

class RawMaterialExcelImportRow {
  final String name;
  final String sku;
  final String unit;
  final double currentStock;
  final double minStockAlert;
  final double weightedAvgCost;
  final String hsnCode;
  final double gstPercent;

  const RawMaterialExcelImportRow({
    required this.name,
    this.sku = '',
    this.unit = 'kg',
    this.currentStock = 0,
    this.minStockAlert = 0,
    this.weightedAvgCost = 0,
    this.hsnCode = '',
    this.gstPercent = 5,
  });
}

class RawMaterialExcelImportResult {
  final String fileName;
  final List<RawMaterialExcelImportRow> rows;

  const RawMaterialExcelImportResult({
    required this.fileName,
    required this.rows,
  });
}
