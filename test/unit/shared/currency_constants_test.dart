import 'package:flutter_test/flutter_test.dart';
import 'package:elajtech/core/constants/currency_constants.dart';

void main() {
  group('CurrencyConstants', () {
    test('codeFor: null/empty/unknown falls back to SAR', () {
      expect(CurrencyConstants.codeFor(null), 'SAR');
      expect(CurrencyConstants.codeFor(''), 'SAR');
      expect(CurrencyConstants.codeFor('usd'), 'USD'); // يمرَّر كما هو بحروف كبيرة
    });
    test('codeFor keeps explicit doctor currency', () {
      expect(CurrencyConstants.codeFor('EGP'), 'EGP');
      expect(CurrencyConstants.codeFor('sar'), 'SAR');
    });
    test('labelFor maps known codes and defaults to Saudi Riyal', () {
      expect(CurrencyConstants.labelFor('EGP'), 'جنية مصري');
      expect(CurrencyConstants.labelFor('SAR'), 'ريال سعودي');
      expect(CurrencyConstants.labelFor(null), 'ريال سعودي');
      expect(CurrencyConstants.labelFor(''), 'ريال سعودي');
    });
  });
}
