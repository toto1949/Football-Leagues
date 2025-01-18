//
//  TeamsDataModel.swift
//  Football-Leagues
//
//  Created by Taoufiq EL Moutaouakil on 1/18/2025.
//

import Foundation

struct LeagueDetailsDataModel: Codable {
    let count: Int?
    let competition: Competition?
    let teams: [Team]?
}

struct Team: Codable {
    let area: Area?
    let id: Int?
    let shortName, tla: String?
    let crest: String?
    let address: String?
    let website: String?
    let founded: Int?
    let clubColors, venue: String?
    let coach: Coach?
}

struct Area: Codable {
    let id: Int?
    let name: String?
    let code: String?
    let flag: String?
}
