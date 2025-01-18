//
//  UIView+Animate.swift
//  Football-Leagues
//
//  Created by Taoufiq EL Moutaouakil on 1/18/2025.
//

import UIKit

extension UIView {
    func animate(closure: @escaping() -> Void, completion: @escaping() -> Void = {}) {
        UIView.animate(withDuration: 0.5, delay: 0.5, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5) {
            closure()
        }completion: { _ in
            completion()
        }
    }
}
