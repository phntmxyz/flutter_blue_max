import "package:flutter_blue_max_linux/flutter_blue_max_linux.dart";
import "package:flutter_test/flutter_test.dart";

void main() {
  group("cccdValueAfterSubscription", () {
    test("a subscription to a characteristic with notifications sets the notification bit", () {
      expect(cccdValueAfterSubscription(enable: true, canNotify: true), [0x01, 0x00]);
    });

    test("a subscription to a characteristic without notifications sets the indication bit", () {
      expect(cccdValueAfterSubscription(enable: true, canNotify: false), [0x02, 0x00]);
    });

    test("ending a subscription clears both bits", () {
      expect(cccdValueAfterSubscription(enable: false, canNotify: true), [0x00, 0x00]);
      expect(cccdValueAfterSubscription(enable: false, canNotify: false), [0x00, 0x00]);
    });
  });
}
