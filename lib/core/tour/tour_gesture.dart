/// The small looping hints a step can show inside its card, for a target that
/// needs data the person does not have yet.
enum TourGesture {
  tap,
  longPress,

  /// A swipe either way.
  swipe,
  swipeLeft,
  swipeRight,
  typeHash,
}
