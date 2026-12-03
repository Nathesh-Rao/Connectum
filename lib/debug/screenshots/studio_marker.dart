/// A string that exists only in the screenshot studio's code. A release build
/// must not contain it: the studio is registered outside release only (see
/// `AppPages.build`), and `test/debug_screenshots` checks that.
const kScreenshotStudioMarker = 'connectum-screenshot-studio-7f3a91c4';
