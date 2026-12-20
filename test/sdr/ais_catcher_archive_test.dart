import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/sdr/ais_catcher_process.dart';

void main() {
  test('extracts the AIS-catcher zip and flattens its root folder', () {
    final temp = Directory.systemTemp.createTempSync('kikais_zip_test');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    final archive = Archive()
      ..add(ArchiveFile.string('ais-catcher-x64/ais-catcher.exe', 'exe'))
      ..add(ArchiveFile.string('ais-catcher-x64/rtlsdr.dll', 'dll'))
      ..add(ArchiveFile.string('ais-catcher-x64/sub/extra.dll', 'extra'));
    final bytes = ZipEncoder().encodeBytes(archive);

    AisCatcherProcess.extractZipBytes(bytes, temp);

    expect(File('${temp.path}/ais-catcher.exe').readAsStringSync(), 'exe');
    expect(File('${temp.path}/rtlsdr.dll').readAsStringSync(), 'dll');
    expect(File('${temp.path}/sub/extra.dll').readAsStringSync(), 'extra');
  });

  test('rejects path traversal entries from a crafted archive', () {
    final parent = Directory.systemTemp.createTempSync('kikais_zip_escape');
    addTearDown(() {
      if (parent.existsSync()) parent.deleteSync(recursive: true);
    });
    final dest = Directory('${parent.path}/dest')..createSync();

    final archive = Archive()
      ..add(ArchiveFile.string('pkg/../../evil.txt', 'nope'))
      ..add(ArchiveFile.string('pkg/C:/absolute.txt', 'nope'))
      ..add(ArchiveFile.string('pkg/ais-catcher.exe', 'exe'));
    AisCatcherProcess.extractZipBytes(ZipEncoder().encodeBytes(archive), dest);

    expect(File('${parent.path}/evil.txt').existsSync(), isFalse);
    expect(File('${dest.path}/evil.txt').existsSync(), isTrue);
    expect(File('${dest.path}/absolute.txt').existsSync(), isTrue);
    expect(File('${dest.path}/ais-catcher.exe').existsSync(), isTrue);
  });

  test('keeps subdirectories of an archive with root-level files', () {
    final temp = Directory.systemTemp.createTempSync('kikais_zip_root');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    final archive = Archive()
      ..add(ArchiveFile.string('AIS-catcher.exe', 'exe'))
      ..add(ArchiveFile.string('Licenses/AIS-catcher', 'gpl'))
      ..add(ArchiveFile.string('plugins/tool.pjs', 'plugin'));
    AisCatcherProcess.extractZipBytes(ZipEncoder().encodeBytes(archive), temp);

    expect(File('${temp.path}/AIS-catcher.exe').readAsStringSync(), 'exe');
    expect(File('${temp.path}/Licenses/AIS-catcher').readAsStringSync(), 'gpl');
    expect(File('${temp.path}/plugins/tool.pjs').readAsStringSync(), 'plugin');
  });
}
