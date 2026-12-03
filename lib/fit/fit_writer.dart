import 'dart:convert';
import 'dart:typed_data';

/// Types de base du protocole FIT (Garmin).
enum FitType {
  enum_(0x00, 1, 0xFF),
  uint8(0x02, 1, 0xFF),
  uint16(0x84, 2, 0xFFFF),
  uint32(0x86, 4, 0xFFFFFFFF),
  uint32z(0x8C, 4, 0),
  string(0x07, 1, 0);

  final int id;
  final int size;
  final int invalid;
  const FitType(this.id, this.size, this.invalid);
}

/// Un champ d'un message FIT. [value] : entier (ou null = invalide), ou
/// chaîne pour [FitType.string] (taille fixe [stringSize] octets).
class FitField {
  final int num;
  final FitType type;
  final Object? value;
  final int stringSize;
  const FitField(this.num, this.type, this.value, {this.stringSize = 0});

  int get size => type == FitType.string ? stringSize : type.size;
}

/// Secondes depuis l'époque FIT (31/12/1989 00:00 UTC).
int fitTime(DateTime d) => d.toUtc().millisecondsSinceEpoch ~/ 1000 - 631065600;

/// Écrit un fichier FIT : en-tête, messages (définition + données), CRC.
class FitWriter {
  final _data = BytesBuilder();
  final _defs = <int, String>{};

  /// Ajoute un message ; une définition est écrite si la structure du
  /// message local [local] change.
  void message(int global, List<FitField> fields, {int local = 0}) {
    final sig =
        '$global:${fields.map((f) => '${f.num}/${f.type.id}/${f.size}').join(',')}';
    if (_defs[local] != sig) {
      _defs[local] = sig;
      _data.addByte(0x40 | local);
      _data.add([0, 0, global & 0xFF, global >> 8, fields.length]);
      for (final f in fields) {
        _data.add([f.num, f.size, f.type.id]);
      }
    }
    _data.addByte(local);
    for (final f in fields) {
      _writeValue(f);
    }
  }

  void _writeValue(FitField f) {
    if (f.type == FitType.string) {
      final bytes = utf8.encode((f.value as String?) ?? '');
      final out = Uint8List(f.stringSize); // zéros = fin de chaîne
      // On garde au moins un octet nul final, sans couper un caractère UTF-8.
      var n = bytes.length.clamp(0, f.stringSize - 1);
      while (n > 0 && n < bytes.length && (bytes[n] & 0xC0) == 0x80) {
        n--;
      }
      out.setRange(0, n, bytes);
      _data.add(out);
      return;
    }
    final v = (f.value as int?) ?? f.type.invalid;
    for (var i = 0; i < f.type.size; i++) {
      _data.addByte((v >> (8 * i)) & 0xFF);
    }
  }

  Uint8List build() {
    final body = _data.toBytes();
    final header = Uint8List(14);
    final h = ByteData.view(header.buffer);
    header[0] = 14;
    header[1] = 0x20; // protocole 2.0
    h.setUint16(2, 21223, Endian.little); // version de profil
    h.setUint32(4, body.length, Endian.little);
    header.setRange(8, 12, ascii.encode('.FIT'));
    h.setUint16(12, fitCrc(header.sublist(0, 12)), Endian.little);
    final out = BytesBuilder()
      ..add(header)
      ..add(body);
    final all = out.toBytes();
    final crc = fitCrc(all);
    return Uint8List.fromList([...all, crc & 0xFF, crc >> 8]);
  }
}

const _crcTable = [
  0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401, //
  0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400,
];

int fitCrc(List<int> bytes) {
  var crc = 0;
  for (final b in bytes) {
    var tmp = _crcTable[crc & 0xF];
    crc = (crc >> 4) & 0x0FFF;
    crc = crc ^ tmp ^ _crcTable[b & 0xF];
    tmp = _crcTable[crc & 0xF];
    crc = (crc >> 4) & 0x0FFF;
    crc = crc ^ tmp ^ _crcTable[(b >> 4) & 0xF];
  }
  return crc;
}
