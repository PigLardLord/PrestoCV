/// Whether UIKit's keyboard is down, from its notices in the order they come.
///
/// A "did hide" alone does not say it. When a field takes the cursor while the keyboard of the field before is on its
/// way down, UIKit cuts that way short and posts its "did hide" later, even after the "did show" of the new field. When
/// the new field gives the cursor up too, the notices read "will show", "did show", "did hide", "will hide", and half a
/// second later the "did hide" that ends the way down. So only a "did hide" that follows a "will hide" counts.
struct KeyboardPlace {
    enum Notice: String {
        case willShow = "will show"
        case didShow = "did show"
        case willHide = "will hide"
        case didHide = "did hide"
    }

    private(set) var isDown = true
    private var isGoingDown = false

    mutating func hear(_ notice: Notice) {
        switch notice {
        case .willShow:
            isDown = false
            isGoingDown = false
        case .didShow:
            break
        case .willHide:
            isDown = false
            isGoingDown = true
        case .didHide where isGoingDown:
            isDown = true
            isGoingDown = false
        case .didHide:
            break
        }
    }
}
