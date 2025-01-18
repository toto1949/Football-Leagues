//
//  TeamViewModelParam.swift
//  Football-Leagues
//
//  Created by Taoufiq EL Moutaouakil on 1/18/2025.
//

import Foundation

struct TeamViewModelParam {
    let coordinator: TeamCoordinator
    let usecase: TeamUsecaseProtcol = TeamUsecase()
    let team: LeagueDetailsViewDataModel
}
