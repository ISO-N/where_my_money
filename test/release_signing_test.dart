import 'package:flutter_test/flutter_test.dart';

import '../tool/verify_release.dart' as release_tool;

void main() {
  const fingerprint =
      '0123456789abcdef0123456789abcdef'
      '0123456789abcdef0123456789abcdef';

  String output(String certificates) =>
      '''Verifies
Verified using v2 scheme (APK Signature Scheme v2): true
Number of signers: 1
$certificates
''';

  for (final signer in [
    'Signer #1',
    'V1 Signer #1:',
    'V2 Signer:',
    'V3.0 Signer: (minSdkVersion=28, maxSdkVersion=32)',
    'V3.1 Signer: (minSdkVersion=33, maxSdkVersion=2147483647)',
    'Signer (minSdkVersion=33, maxSdkVersion=2147483647)',
  ]) {
    test('reads the pinned certificate from $signer output', () {
      expect(
        release_tool.validateApkSigning(
          output('$signer certificate SHA-256 digest: $fingerprint'),
          fingerprint,
        ),
        fingerprint,
      );
    });
  }

  test('one certificate repeated across signature schemes is accepted', () {
    expect(
      release_tool.validateApkSigning(
        output('''V1 Signer #1: certificate SHA-256 digest: $fingerprint
V2 Signer: certificate SHA-256 digest: $fingerprint
V3.0 Signer: (minSdkVersion=28, maxSdkVersion=2147483647) certificate SHA-256 digest: $fingerprint
'''),
        fingerprint,
      ),
      fingerprint,
    );
  });

  test('a different certificate in any signature scheme is rejected', () {
    expect(
      () => release_tool.validateApkSigning(
        output('''V1 Signer #1: certificate SHA-256 digest: $fingerprint
V2 Signer: certificate SHA-256 digest: ${'f' * 64}
'''),
        fingerprint,
      ),
      throwsFormatException,
    );
  });

  test(
    'a certificate mismatch reports the expected and actual fingerprints',
    () {
      final actual = 'f' * 64;
      expect(
        () => release_tool.validateApkSigning(
          output('V2 Signer: certificate SHA-256 digest: $actual'),
          fingerprint,
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            allOf(contains('预期：$fingerprint'), contains('实际：$actual')),
          ),
        ),
      );
    },
  );

  test('public keys and source stamps cannot satisfy certificate pinning', () {
    final unrelatedDigests =
        '''V2 Signer: public key SHA-256 digest: $fingerprint
Source Stamp Signer: certificate SHA-256 digest: $fingerprint
''';
    expect(
      () => release_tool.validateApkSigning(
        output('''V2 Signer: certificate SHA-256 digest: ${'f' * 64}
$unrelatedDigests'''),
        fingerprint,
      ),
      throwsFormatException,
    );
    expect(
      () => release_tool.validateApkSigning(
        output(unrelatedDigests),
        fingerprint,
      ),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          '无法从 apksigner 输出读取 APK 签名证书 SHA-256 指纹',
        ),
      ),
    );
  });

  test('modern output still requires a valid APK and exactly one signer', () {
    final valid = output('V2 Signer: certificate SHA-256 digest: $fingerprint');
    for (final invalid in [
      valid.replaceFirst('Verifies\n', ''),
      valid.replaceFirst('Number of signers: 1', 'Number of signers: 2'),
      valid.replaceFirst('Number of signers: 1', 'Number of signers: 0'),
      valid.replaceFirst('Number of signers: 1', ''),
    ]) {
      expect(
        () => release_tool.validateApkSigning(invalid, fingerprint),
        throwsFormatException,
      );
    }
  });
}
