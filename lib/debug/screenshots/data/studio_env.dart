/// What the studio needs to know about where it runs. A widget test sets
/// [isHeadless]: the PDF engine is a native plugin that a test cannot load, so
/// the PDF page is drawn by a stand-in there. On a device it is the real one.
class StudioEnv {
  StudioEnv._();

  static bool isHeadless = false;
}
