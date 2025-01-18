//
//  LaunchScreenCoordinator.swift
//  Football-Leagues
//
//  Created by Taoufiq EL Moutaouakil on 1/18/2025.
//

import UIKit

protocol LaunchScreenCoordinatorProtocol: AnyCoordinator {
    func onFinishLoading()
}
class LaunchScreenCoordinator: LaunchScreenCoordinatorProtocol {
    var navigationController: UINavigationController?
    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }
    func start() {
        guard let navigationController = navigationController else {return}
        let vc = LaunchScreen(coordinator: self)
        navigationController.setViewControllers([vc], animated: false)
    }
    func onFinishLoading() {
        guard let navigationController = navigationController else {return}
        let leagueCoordinator = LeaguesCoordinator(navigationController: navigationController)
        leagueCoordinator.start()
    }
}
