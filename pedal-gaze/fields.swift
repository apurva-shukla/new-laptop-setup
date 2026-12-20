import Cocoa

func read(_ el: AXUIElement, _ attr: String) -> AnyObject? {
  var v: CFTypeRef?
  AXUIElementCopyAttributeValue(el, attr as CFString, &v)
  return v
}
func rect(_ el: AXUIElement) -> CGRect? {
  var p = CGPoint.zero
  var s = CGSize.zero
  guard let a = read(el, "AXPosition"), let b = read(el, "AXSize"),
    AXValueGetValue(a as! AXValue, .cgPoint, &p), AXValueGetValue(b as! AXValue, .cgSize, &s)
  else { return nil }
  return CGRect(origin: p, size: s)
}
func fields(_ win: AXUIElement) -> [(AXUIElement, CGRect)] {
  var result: [(AXUIElement, CGRect)] = []
  var n = 0
  func visit(_ el: AXUIElement, _ depth: Int) {
    n += 1
    guard depth < 35, n < 1500 else { return }
    let role = read(el, "AXRole") as? String ?? ""
    if ["AXTextArea", "AXTextField", "AXComboBox", "AXSearchField"].contains(role) {
      if read(el, "AXSubrole") as? String != "AXSecureTextField", let r = rect(el), r.width > 45,
        r.height > 10
      {
        result.append((el, r))
      }
      return
    }
    if ["AXStaticText", "AXButton", "AXImage", "AXLink", "AXMenuBar"].contains(role) { return }
    for c in read(el, "AXChildren") as? [AXUIElement] ?? [] { visit(c, depth + 1) }
  }
  visit(win, 0)
  return result
}
