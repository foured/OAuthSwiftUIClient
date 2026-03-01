//
//  ProfileViewModel.swift
//  OAuth
//
//  Created by Иван Топоров on 01.03.2026.
//

import SwiftUI
import Combine

@MainActor
class ProfileViewModel: ObservableObject {
    @Published var profile: UserProfile?
    @Published var jwtPayload: JWTPayload?
    @Published var isLoadingProfile = false
    @Published var showingTokenInfo = false
    
    @ObservedObject var tokenService: TokenRefreshService
    private let oauthClient: OAuth21Client
    private var cancellables = Set<AnyCancellable>()
    
    var timeUntilExpiry: TimeInterval {
        tokenService.timeUntilExpiry
    }
    
    var expiryMessage: String {
        tokenService.expiryMessage
    }
    
    var isRefreshing: Bool {
        tokenService.isRefreshing
    }
    
    init(oauthClient: OAuth21Client) {
        self.oauthClient = oauthClient
        self.tokenService = TokenRefreshService()
        
        // Подписка на изменения токена
        tokenService.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }
    
    func loadProfile() async {
        isLoadingProfile = true
        defer { isLoadingProfile = false }
        
        do {
            let userInfo = try await oauthClient.fetchUserInfo()
            
            // Создаем профиль из полученных данных
            if let sub = userInfo["sub"] as? String {
                let newProfile = UserProfile(
                    sub: sub,
                    name: userInfo["name"] as? String,
                    email: userInfo["email"] as? String,
                    updated_at: userInfo["updated_at"] as? Int
                )
                
                self.profile = newProfile
            }
            
            // Декодируем JWT
            if let accessToken = KeychainHelper.shared.load(for: "access_token") {
                self.jwtPayload = oauthClient.decodeJWT(accessToken)
            }
        } catch {
            oauthClient.errorMessage = error.localizedDescription
        }
    }
    
    func refreshToken() async {
        await tokenService.refreshTokenIfNeeded()
    }
    
    func logout() {
        tokenService.stopMonitoring()
        oauthClient.logout()
    }
    
    func startMonitoring() {
        tokenService.startMonitoring(client: oauthClient)
    }
    
    func stopMonitoring() {
        tokenService.stopMonitoring()
    }
    
    var shouldShowExpiryWarning: Bool {
        tokenService.timeUntilExpiry < 60 && tokenService.timeUntilExpiry > 0
    }
}
