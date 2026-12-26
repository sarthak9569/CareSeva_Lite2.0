import 'package:careseva_core/careseva_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ClinicCodeParser', () {
    test('extracts valid CS code from raw, lower, bare, and URL payloads', () {
      expect(ClinicCodeParser.extract('CS-7K4M92'), 'CS-7K4M92');
      expect(ClinicCodeParser.extract('  cs-7k4m92  '), 'CS-7K4M92');
      expect(ClinicCodeParser.extract('7k4m92'), 'CS-7K4M92');
      expect(
        ClinicCodeParser.extract('https://careseva.app/c/CS-7K4M92'),
        'CS-7K4M92',
      );
      expect(
        ClinicCodeParser.extract('careseva://clinic/CS-7K4M92'),
        'CS-7K4M92',
      );
    });

    test('rejects invalid clinic codes with ambiguous chars 0/O/1/I', () {
      expect(ClinicCodeParser.extract(''), isNull);
      expect(ClinicCodeParser.extract('CS-0O1I23'), isNull);
      expect(ClinicCodeParser.extract('HELLO'), isNull);
    });
  });

  group('CareSevaValidators', () {
    test('validates Indian mobile numbers and pincodes', () {
      expect(CareSevaValidators.indianMobile('9876543210'), isNull);
      expect(CareSevaValidators.indianMobile('+91 98765 43210'), isNull);
      expect(CareSevaValidators.indianMobile('12345'), isNotNull);

      expect(CareSevaValidators.pincode('560001'), isNull);
      expect(CareSevaValidators.pincode('56001'), isNotNull);
    });
  });

  group('CareSevaFormatters', () {
    test('formats token numbers and wait estimates', () {
      expect(CareSevaFormatters.tokenNumber(0), '—');
      expect(CareSevaFormatters.tokenNumber(7), '#07');
      expect(CareSevaFormatters.tokenNumber(18), '#18');

      expect(CareSevaFormatters.estimatedWait(0), 'Up next');
      expect(CareSevaFormatters.estimatedWait(25), '~25 min');
      expect(CareSevaFormatters.estimatedWait(60), '~1h');
      expect(CareSevaFormatters.estimatedWait(75), '~1h 15m');
    });

    test('normalizes Indian mobile to E.164', () {
      expect(
        CareSevaFormatters.normalizeIndianMobile('9876543210'),
        '+919876543210',
      );
    });
  });
}
