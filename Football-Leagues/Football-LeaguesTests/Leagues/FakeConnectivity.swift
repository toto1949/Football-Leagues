//
//  FakeConnectivity.swift
//  Football-LeaguesTests
//
//  Created by Taoufiq EL Moutaouakil on 1/18/2025.
//

import Foundation
import Football_Leagues
class FakeConnectivity: ConnectivityProtocol {
    var connected: Bool
    init(connected: Bool) {
        self.connected = connected
    }
    func isConnected(completion: @escaping (Bool) -> Void) {
        completion(connected)
    }
}
