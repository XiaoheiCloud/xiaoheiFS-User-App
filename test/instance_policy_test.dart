import 'package:flutter_test/flutter_test.dart';
import 'package:opensource_userapp/core/utils/instance_policy.dart';

void main() {
  Map caps(List features) => {
    'capabilities': {
      'automation': {
        'features': features,
        'port_mapping_protocols': ['tcp+udp', 'bogus', 'udp', 'udp'],
      },
    },
  };
  test('port mapping respects the running plugin and each rule', () {
    expect(mappingProtocols({}), isEmpty);
    expect(mappingProtocols(caps([])), ['udp', 'tcp+udp']);
    for (final x in ['22.5', '+22', '65536', '0', '0x22', '']) {
      expect(validPort(x), false);
    }
    expect(validPort('65535'), true);
    expect(mappedAddress('', '1.2.3.4:22', '8888'), '1.2.3.4:8888');
    expect(mappedAddress('[::1]:80', 'a', '150-160'), '[::1]:150-160');
    expect(mappedAddress('::1', 'a', '53'), '[::1]:53');
  });
  test(
    'disk bounds use the line step, including fixed and shrinkable disks',
    () {
      final base = {'min': 0, 'max': 20, 'step': 5};
      expect(diskPolicy({}, base, 28, 20)['min'], 10);
      expect(diskPolicy(caps(['disk_shrink']), base, 28, 20)['min'], 0);
      expect(
        diskPolicy(caps(['disk_fixed']), base, 28, 20)['impossible'],
        true,
      );
      expect(diskPolicy(caps(['disk_fixed']), base, 30, 20)['max'], 10);
      expect(
        diskPolicy(caps(['disk_fixed']), base, 20, 30)['impossible'],
        true,
      );
    },
  );
  test('missing samples are not zero', () {
    expect(sample(0), 0);
    expect(sample(-1), isNull);
    expect(sample('NaN'), isNull);
    expect(sample(null, traffic: true), isNull);
    expect(sample('125000', traffic: true), 1);
  });
}
