import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

void main() {
  runApp(const VoterSlipApp());
}

class VoterSlipApp extends StatelessWidget {
  const VoterSlipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ভোটার খুঁজুন',
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xFF1F6E56),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1F6E56),
          primary: const Color(0xFF1F6E56),
        ),
        useMaterial3: true,
      ),
      home: const VoterSearchPage(),
    );
  }
}

class VoterSearchPage extends StatefulWidget {
  const VoterSearchPage({super.key});

  @override
  State<VoterSearchPage> createState() => _VoterSearchPageState();
}

class _VoterSearchPageState extends State<VoterSearchPage> {
  static const Color _brandGreen = Color(0xFF1F6E56);

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _fatherController = TextEditingController();
  final TextEditingController _motherController = TextEditingController();
  final TextEditingController _dobController = TextEditingController();
  final TextEditingController _candidateController = TextEditingController();
  final TextEditingController _symbolController = TextEditingController();

  String _gender = 'পুরুষ';
  String _area = 'সব এরিয়া';
  List<String> _areas = ['সব এরিয়া'];

  List<List<String>> _voters = [];
  List<List<String>> _results = [];
  String _status = 'অফলাইন CSV লোড করুন';

  List<BluetoothInfo> _devices = [];
  String? _selectedMac;
  bool _isConnected = false;

  @override
  void dispose() {
    _nameController.dispose();
    _fatherController.dispose();
    _motherController.dispose();
    _dobController.dispose();
    _candidateController.dispose();
    _symbolController.dispose();
    super.dispose();
  }

  Future<void> _loadCsvFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (result == null || result.files.single.path == null) return;

      final file = File(result.files.single.path!);
      final content = await file.readAsString(encoding: utf8);
      final rows = const CsvToListConverter(shouldParseNumbers: false).convert(content);

      final parsed = rows
          .map((row) => row.map((cell) => cell.toString().trim()).toList())
          .where((row) => row.any((cell) => cell.isNotEmpty))
          .toList();

      final areaSet = <String>{'সব এরিয়া'};
      for (final row in parsed) {
        if (row.length >= 6 && row[5].isNotEmpty) {
          areaSet.add(row[5]);
        }
      }

      setState(() {
        _voters = parsed;
        _results = parsed;
        _areas = areaSet.toList();
        _area = 'সব এরিয়া';
        _status = 'CSV লোড হয়েছে: ${parsed.length} টি রেকর্ড';
      });
    } catch (e) {
      setState(() => _status = 'CSV লোড ব্যর্থ: $e');
    }
  }

  void _searchVoters() {
    final nameQ = _nameController.text.trim().toLowerCase();
    final fatherQ = _fatherController.text.trim().toLowerCase();
    final motherQ = _motherController.text.trim().toLowerCase();
    final dobQ = _dobController.text.trim().toLowerCase();
    final genderQ = _gender.trim();
    final areaQ = _area.trim();

    final filtered = _voters.where((row) {
      final joined = row.join(' ').toLowerCase();
      final matchName = nameQ.isEmpty || joined.contains(nameQ);
      final matchFather = fatherQ.isEmpty || joined.contains(fatherQ);
      final matchMother = motherQ.isEmpty || joined.contains(motherQ);
      final matchDob = dobQ.isEmpty || joined.contains(dobQ);
      final matchGender = genderQ == 'সব' || joined.contains(genderQ.toLowerCase());
      final matchArea = areaQ == 'সব এরিয়া' || joined.contains(areaQ.toLowerCase());
      return matchName && matchFather && matchMother && matchDob && matchGender && matchArea;
    }).toList();

    setState(() {
      _results = filtered;
      _status = 'পাওয়া গেছে: ${filtered.length} টি ফলাফল';
    });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ResultsSheet(
        results: filtered,
        onPrint: _printSlip,
      ),
    );
  }

  Future<void> _scanBluetooth() async {
    try {
      final enabled = await PrintBluetoothThermal.bluetoothEnabled;
      if (!enabled) {
        setState(() => _status = 'Bluetooth চালু করুন');
        return;
      }
      final list = await PrintBluetoothThermal.pairedBluetooths;
      setState(() {
        _devices = list;
        _selectedMac = list.isNotEmpty ? list.first.macAdress : null;
        _status = list.isEmpty ? 'Paired প্রিন্টার নেই' : '${list.length} টি প্রিন্টার পাওয়া গেছে';
      });
    } catch (e) {
      setState(() => _status = 'Bluetooth এরর: $e');
    }
  }

  Future<void> _connectPrinter() async {
    if (_selectedMac == null) return;
    try {
      final ok = await PrintBluetoothThermal.connect(macPrinterAddress: _selectedMac!);
      setState(() {
        _isConnected = ok;
        _status = ok ? 'প্রিন্টার কানেক্টেড' : 'কানেক্ট করা যায়নি';
      });
    } catch (e) {
      setState(() => _status = 'কানেকশন এরর: $e');
    }
  }

  Future<void> _printSlip(List<String> row) async {
    try {
      final connected = await PrintBluetoothThermal.connectionStatus;
      if (!connected) {
        setState(() => _status = 'আগে Bluetooth প্রিন্টার কানেক্ট করুন');
        return;
      }

      final candidate = _candidateController.text.trim();
      final symbol = _symbolController.text.trim();
      final slip = StringBuffer()
        ..writeln('==============================')
        ..writeln('         VOTER SLIP')
        ..writeln('==============================')
        ..writeln('Candidate: $candidate')
        ..writeln('Symbol   : $symbol')
        ..writeln('------------------------------')
        ..writeln(row.join(' | '))
        ..writeln('==============================')
        ..writeln('\n\n');

      await PrintBluetoothThermal.writeBytes(utf8.encode(slip.toString()));
      setState(() => _status = 'স্লিপ প্রিন্ট পাঠানো হয়েছে');
    } catch (e) {
      setState(() => _status = 'প্রিন্ট ব্যর্থ: $e');
    }
  }

  void _openPrinterDialog() {
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('অফলাইন CSV ও প্রিন্টার'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton.icon(
                  onPressed: () async {
                    await _loadCsvFile();
                    setDialogState(() {});
                  },
                  icon: const Icon(Icons.upload_file),
                  label: const Text('CSV ফাইল লোড'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _candidateController,
                  decoration: const InputDecoration(
                    labelText: 'প্রার্থীর নাম',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _symbolController,
                  decoration: const InputDecoration(
                    labelText: 'মার্কার নাম',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          await _scanBluetooth();
                          setDialogState(() {});
                        },
                        child: const Text('স্ক্যান'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _selectedMac == null
                            ? null
                            : () async {
                                await _connectPrinter();
                                setDialogState(() {});
                              },
                        child: Text(_isConnected ? 'যুক্ত' : 'কানেক্ট'),
                      ),
                    ),
                  ],
                ),
                if (_devices.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: _selectedMac,
                    items: _devices
                        .map((d) => DropdownMenuItem(
                              value: d.macAdress,
                              child: Text('${d.name} (${d.macAdress})'),
                            ))
                        .toList(),
                    onChanged: (v) => setDialogState(() => _selectedMac = v),
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                ],
                const SizedBox(height: 8),
                Text(_status, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('বন্ধ')),
          ],
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String label, {bool highlight = false}) {
    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: highlight ? const Color(0xFF5D4C76) : const Color(0xFFB8C2BE),
          width: highlight ? 1.8 : 1.1,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _brandGreen, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _brandGreen,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  const SizedBox(width: 40),
                  const Expanded(
                    child: Text(
                      'ভোটার খুঁজুন',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _openPrinterDialog,
                    icon: const Icon(Icons.settings, color: Colors.white),
                    tooltip: 'CSV ও প্রিন্টার',
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      TextField(
                        controller: _nameController,
                        decoration: _fieldDecoration('নাম (বাংলায়)'),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _fatherController,
                        decoration: _fieldDecoration('পিতার নাম'),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _motherController,
                        decoration: _fieldDecoration('মাতার নাম'),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: _gender,
                        decoration: _fieldDecoration('লিঙ্গ'),
                        items: const ['সব', 'পুরুষ', 'মহিলা']
                            .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                            .toList(),
                        onChanged: (v) => setState(() => _gender = v ?? 'পুরুষ'),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _dobController,
                        decoration: _fieldDecoration('জন্ম তারিখ (dd-mm-yyyy)'),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: _area,
                        decoration: _fieldDecoration('ভোটার এরিয়া', highlight: true),
                        items: _areas
                            .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                            .toList(),
                        onChanged: (v) => setState(() => _area = v ?? 'সব এরিয়া'),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _searchVoters,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _brandGreen,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'সার্চ করুন',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _status,
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              color: _brandGreen,
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                children: [
                  TextButton.icon(
                    onPressed: _openPrinterDialog,
                    icon: const Icon(Icons.print, color: Colors.white, size: 18),
                    label: const Text(
                      'CSV লোড ও Bluetooth প্রিন্টার সেটআপ',
                      style: TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ),
                  const Text(
                    'Version: 3.1.0',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultsSheet extends StatelessWidget {
  final List<List<String>> results;
  final Future<void> Function(List<String> row) onPrint;

  const _ResultsSheet({required this.results, required this.onPrint});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      builder: (_, controller) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Text(
              'সার্চ ফলাফল (${results.length})',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: results.isEmpty
                  ? const Center(child: Text('কোনো ভোটার পাওয়া যায়নি'))
                  : ListView.builder(
                      controller: controller,
                      itemCount: results.length,
                      itemBuilder: (_, i) {
                        final row = results[i];
                        return Card(
                          child: ListTile(
                            title: Text(row.join(' | ')),
                            trailing: IconButton(
                              icon: const Icon(Icons.print),
                              onPressed: () => onPrint(row),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
