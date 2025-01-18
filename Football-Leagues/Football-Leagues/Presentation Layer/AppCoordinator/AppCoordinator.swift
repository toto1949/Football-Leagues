//
//  AppCoordinator.swift
//  Football-Leagues
//
//  Created by Taoufiq EL Moutaouakil on 1/18/2025.
//

import UIKit

protocol AnyCoordinator {
    var navigationController: UINavigationController? { get set }
    func start()
}

struct AppCoordinator: AnyCoordinator {
    var navigationController: UINavigationController?

    func start() {
        guard let navigationController = navigationController else {return}
        let launchScreen = LaunchScreenCoordinator(navigationController: navigationController)
        launchScreen.start()
    }
}
