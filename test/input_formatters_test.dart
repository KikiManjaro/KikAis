import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/host_input_formatter.dart';
import 'package:kik_ais/ip_address_input_formatter.dart';
import 'package:kik_ais/port_input_formatter.dart';

TextEditingValue _value(String text) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: text.length),
);

String _apply(TextInputFormatter formatter, String oldText, String newText) {
  return formatter.formatEditUpdate(_value(oldText), _value(newText)).text;
}

void main() {
  group('PortInputFormatter', () {
    final formatter = PortInputFormatter();

    test('accepts digits within 0..65535', () {
      expect(_apply(formatter, '6553', '65535'), '65535');
      expect(_apply(formatter, '', '0'), '0');
      expect(_apply(formatter, '', ''), '');
    });

    test('rejects out-of-range and non-numeric text', () {
      expect(_apply(formatter, '65535', '65536'), '65535');
      expect(_apply(formatter, '12', '12a'), '12');
      expect(_apply(formatter, '1', '-1'), '1');
      expect(_apply(formatter, '1', '999999'), '1');
    });
  });

  group('HostInputFormatter', () {
    final formatter = HostInputFormatter();

    test('accepts hostnames and IP addresses', () {
      expect(_apply(formatter, '', 'ais.example.com'), 'ais.example.com');
      expect(_apply(formatter, '', '192.168.1.10'), '192.168.1.10');
      expect(_apply(formatter, '', 'my-host-01'), 'my-host-01');
    });

    test('rejects spaces and unsafe characters', () {
      expect(_apply(formatter, 'host', 'host name'), 'host');
      expect(_apply(formatter, 'host', 'host/path'), 'host');
      expect(_apply(formatter, 'host', 'host;rm'), 'host');
    });
  });

  group('IpAddressInputFormatter', () {
    final formatter = IpAddressInputFormatter();

    test('accepts partial and complete IPv4 text', () {
      expect(_apply(formatter, '', '10.0.0.1'), '10.0.0.1');
      expect(_apply(formatter, '', '255.255.255'), '255.255.255');
    });

    test('rejects segments over three digits and letters', () {
      expect(_apply(formatter, '10.0', '10.0.0.1000'), '10.0');
      expect(_apply(formatter, '10', '10a'), '10');
    });
  });
}
