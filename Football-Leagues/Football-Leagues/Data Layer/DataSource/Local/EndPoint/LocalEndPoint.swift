//
//  LocalFetchType.swift
//  Football-Leagues
//
//  Created by Taoufiq EL Moutaouakil on 1/18/2025.
//

import Foundation

enum LocalEndPoint {
    case leagues
    case teams(code: String)
    case games(id: Int)
    case staff(id: Int)
}
