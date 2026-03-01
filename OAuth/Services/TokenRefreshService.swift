//
//  TokenRefreshService.swift
//  OAuth
//
//  Created by Иван Топоров on 01.03.2026.
//

import Foundation

@MainActor
class TokenRefreshService: ObservableObject {
    @Published var isRefreshing = false
    @Published var timeUntilExpiry: TimeInterval = 0
    @Published var expiryMessage = ""
    
    private var refreshTask: Task<Void, Never>?
    private weak var timer: Timer?
    private weak var oauthClient: OAuth21Client?
    
    func startMonitoring(client: OAuth21Client) {
        self.oauthClient = client
        updateExpiryInfo()
        
        // Таймер для обновления информации о времени
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateExpiryInfo()
            }
        }
    }
    
    func updateExpiryInfo() {
        guard let client = oauthClient,
              let accessToken = KeychainHelper.shared.load(for: "access_token") else {
            timeUntilExpiry = 0
            expiryMessage = "token.noSession".localized
            return
        }
        
        if let payload = client.decodeJWT(accessToken) {
            timeUntilExpiry = payload.timeRemaining
            
            if timeUntilExpiry > 0 {
                let minutes = Int(timeUntilExpiry / 60)
                let seconds = Int(timeUntilExpiry.truncatingRemainder(dividingBy: 60))
                if minutes > 0 {
                    expiryMessage = String(format: "token.expiresIn".localized + " %dm %ds", minutes, seconds)
                } else {
                    expiryMessage = String(format: "token.expiresIn".localized + " %ds", seconds)
                }
                
                // Автоматически обновляем если осталось меньше 30 секунд
                if timeUntilExpiry < 30 {
                    Task {
                        await refreshTokenIfNeeded()
                    }
                }
            } else {
                expiryMessage = "token.expired".localized
                // Автоматически пробуем обновить
                Task {
                    await refreshTokenIfNeeded()
                }
            }
        }
    }
    
    func refreshTokenIfNeeded() async {
        guard let client = oauthClient,
              !isRefreshing else { return }
        
        isRefreshing = true
        
        do {
            try await client.refreshAccessToken()
            isRefreshing = false
            updateExpiryInfo()
        } catch {
            isRefreshing = false
            if let oauthError = error as? OAuthError {
                client.errorMessage = oauthError.errorDescription
            } else {
                client.errorMessage = error.localizedDescription
            }
        }
    }
    
    nonisolated func stopMonitoring() {
        Task { @MainActor in
            self.timer?.invalidate()
            self.timer = nil
            self.refreshTask?.cancel()
            self.refreshTask = nil
        }
    }
    
    deinit {
        stopMonitoring()
    }
}
