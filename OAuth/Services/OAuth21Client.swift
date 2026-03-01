//
//  OAuth21Client.swift
//  cli-oauth21
//  Created by Dmitry Alexandrov on 27.10.2025.
//

import Foundation
import CryptoKit

// MARK: - OAuth 2.1 Client
public class OAuth21Client: ObservableObject {
    private let baseURL = "http://localhost:3000"
    var clientId: String?
    private var codeVerifier: String?
    
    @Published public var isAuthenticated = false
    @Published public var userInfo: [String: Any]?
    @Published public var errorMessage: String?
    @Published public var notificationMessage: String?
    
    public init() {
        // Восстанавливаем clientId при инициализации
        clientId = UserDefaults.standard.string(forKey: "oauth_client_id")
    }
    
    // MARK: - Client Registration
    public func registerClient(clientName: String) async throws {
        guard let url = URL(string: "\(baseURL)/client-registration") else {
            throw OAuthError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "client_name": clientName,
            "redirect_uris": ["demoapp://oauth-callback"],
            "client_type": "public"
        ]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw OAuthError.serverError("Invalid response from server")
            }
            
            switch httpResponse.statusCode {
            case 200:
                let clientInfo = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                clientId = clientInfo?["client_id"] as? String
                
                if let clientId = clientId {
                    print("Client registered successfully: \(clientId)")
                    UserDefaults.standard.set(clientId, forKey: "oauth_client_id")
                    
                    await MainActor.run {
                        self.notificationMessage = "notification.clientRegistered".localized
                    }
                } else {
                    throw OAuthError.serverError("Client ID not found in response")
                }
                
            case 400:
                let errorMessage = String(data: data, encoding: .utf8) ?? "Invalid request"
                throw OAuthError.badRequest(errorMessage)
                
            case 429:
                throw OAuthError.tooManyRequests
                
            default:
                let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
                throw OAuthError.serverError("Client registration failed: \(errorMessage)")
            }
        } catch let error as URLError {
            throw OAuthError.networkError(error)
        } catch {
            throw error
        }
    }
    
    // MARK: - User Registration
    public func registerUser(username: String, password: String) async throws {
        guard let url = URL(string: "\(baseURL)/user/register") else {
            throw OAuthError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "username": username,
            "password": password
        ]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw OAuthError.serverError("Invalid response from server")
            }
            
            switch httpResponse.statusCode {
            case 201:
                print("User \(username) registered successfully")
                await MainActor.run {
                    self.notificationMessage = "notification.userRegistered".localized
                }
                
            case 400:
                let errorMessage = String(data: data, encoding: .utf8) ?? "Invalid request"
                throw OAuthError.badRequest(errorMessage)
                
            case 409:
                throw OAuthError.serverError("User already exists")
                
            case 429:
                throw OAuthError.tooManyRequests
                
            default:
                let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
                throw OAuthError.serverError("User registration failed: \(errorMessage)")
            }
        } catch let error as URLError {
            throw OAuthError.networkError(error)
        } catch {
            throw error
        }
    }
    
    // MARK: - OAuth 2.1 Authentication Flow
    public func authenticate(username: String, password: String) async throws -> [String: Any] {
        // Восстанавливаем clientId если он был сохранен
        if clientId == nil {
            clientId = UserDefaults.standard.string(forKey: "oauth_client_id")
        }
        
        guard let clientId = clientId else {
            throw OAuthError.clientNotRegistered
        }
        
        print("=== AUTHENTICATION STARTED ===")
        
        // Generate PKCE code verifier and challenge
        let (codeVerifier, codeChallenge) = generatePKCE()
        self.codeVerifier = codeVerifier
        
        do {
            // Step 1: Get authorization code
            let authResponse = try await requestAuthorizationCode(
                username: username,
                password: password,
                clientId: clientId,
                codeChallenge: codeChallenge
            )
            
            guard let authCode = authResponse["authorization_code"] as? String else {
                throw OAuthError.invalidResponse
            }
            
            // Step 2: Exchange code for tokens
            let tokens = try await exchangeCodeForTokens(
                authCode: authCode,
                clientId: clientId,
                codeVerifier: codeVerifier
            )
            
            // Store tokens
            if let accessToken = tokens["access_token"] as? String {
                KeychainHelper.shared.save(accessToken, for: "access_token")
            }
            if let refreshToken = tokens["refresh_token"] as? String {
                KeychainHelper.shared.save(refreshToken, for: "refresh_token")
            }
            
            await MainActor.run {
                self.isAuthenticated = true
                self.notificationMessage = "notification.loggedIn".localized
            }
            
            return tokens
            
        } catch let error as URLError {
            throw OAuthError.networkError(error)
        } catch {
            throw error
        }
    }
    
    // MARK: - Token Refresh
    public func refreshAccessToken() async throws {
        guard let refreshToken = KeychainHelper.shared.load(for: "refresh_token") else {
            throw OAuthError.noRefreshToken
        }
        
        guard let clientId = clientId ?? UserDefaults.standard.string(forKey: "oauth_client_id") else {
            throw OAuthError.clientNotRegistered
        }
        
        guard let url = URL(string: "\(baseURL)/oauth/token") else {
            throw OAuthError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientId
        ]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw OAuthError.serverError("Invalid response")
            }
            
            switch httpResponse.statusCode {
            case 200:
                guard let tokens = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw OAuthError.invalidResponse
                }
                
                // Сохраняем новые токены
                if let accessToken = tokens["access_token"] as? String {
                    KeychainHelper.shared.save(accessToken, for: "access_token")
                    
                    await MainActor.run {
                        self.notificationMessage = "notification.tokenRefreshed".localized
                    }
                }
                
                if let newRefreshToken = tokens["refresh_token"] as? String {
                    KeychainHelper.shared.save(newRefreshToken, for: "refresh_token")
                }
                
            case 400:
                let errorMessage = String(data: data, encoding: .utf8) ?? "Invalid request"
                throw OAuthError.badRequest(errorMessage)
                
            case 401:
                // Refresh token expired, need to re-authenticate
                await MainActor.run {
                    self.isAuthenticated = false
                }
                throw OAuthError.unauthorized
                
            case 429:
                throw OAuthError.tooManyRequests
                
            default:
                let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
                throw OAuthError.serverError("Token refresh failed: \(errorMessage)")
            }
        } catch let error as URLError {
            throw OAuthError.networkError(error)
        } catch {
            throw error
        }
    }
    
    // MARK: - Check Authentication Status
    public func checkAuthenticationStatus() async {
        // Проверяем наличие access token
        guard let accessToken = KeychainHelper.shared.load(for: "access_token") else {
            await MainActor.run {
                self.isAuthenticated = false
            }
            return
        }
        
        // Проверяем не истек ли токен
        if let payload = decodeJWT(accessToken) {
            if payload.isExpired {
                // Пробуем обновить
                do {
                    try await refreshAccessToken()
                    await MainActor.run {
                        self.isAuthenticated = true
                    }
                    
                    // Загружаем user info
                    try? await fetchUserInfo()
                    
                } catch {
                    await MainActor.run {
                        self.isAuthenticated = false
                        self.errorMessage = "error.sessionExpired".localized
                    }
                }
            } else {
                await MainActor.run {
                    self.isAuthenticated = true
                }
                
                // Загружаем user info
                do {
                    _ = try await fetchUserInfo()
                } catch {
                    print("Failed to fetch user info: \(error)")
                }
            }
        } else {
            await MainActor.run {
                self.isAuthenticated = false
            }
        }
    }
    
    // MARK: - PKCE Implementation
    private func generatePKCE() -> (verifier: String, challenge: String) {
        let verifier = generateRandomString(length: 43)
        let challenge = generateCodeChallenge(verifier: verifier)
        return (verifier, challenge)
    }

    private func generateCodeChallenge(verifier: String) -> String {
        let verifierData = Data(verifier.utf8)
        let hash = Data(SHA256.hash(data: verifierData))
        return base64URLEncode(hash)
    }
    
    private func generateRandomString(length: Int) -> String {
        let characters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"
        return String((0..<length).map { _ in characters.randomElement()! })
    }
    
    private func base64URLEncode(_ data: Data) -> String {
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    
    // MARK: - OAuth Endpoints
    private func requestAuthorizationCode(username: String, password: String, clientId: String, codeChallenge: String) async throws -> [String: Any] {
        guard let url = URL(string: "\(baseURL)/oauth/authorize") else {
            throw OAuthError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "username": username,
            "password": password,
            "client_id": clientId,
            "redirect_uri": "demoapp://oauth-callback",
            "code_challenge": codeChallenge,
            "code_challenge_method": "S256",
            "scope": "openid profile"
        ]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OAuthError.serverError("Invalid response")
        }
        
        switch httpResponse.statusCode {
        case 200:
            guard let responseData = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw OAuthError.invalidResponse
            }
            return responseData
            
        case 400:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Invalid request"
            throw OAuthError.badRequest(errorMessage)
            
        case 401:
            throw OAuthError.unauthorized
            
        case 429:
            throw OAuthError.tooManyRequests
            
        default:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw OAuthError.serverError("Authorization failed: \(errorMessage)")
        }
    }
    
    private func exchangeCodeForTokens(authCode: String, clientId: String, codeVerifier: String) async throws -> [String: Any] {
        guard let url = URL(string: "\(baseURL)/oauth/token") else {
            throw OAuthError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "grant_type": "authorization_code",
            "code": authCode,
            "client_id": clientId,
            "redirect_uri": "demoapp://oauth-callback",
            "code_verifier": codeVerifier
        ]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OAuthError.serverError("Invalid response")
        }
        
        switch httpResponse.statusCode {
        case 200:
            guard let tokens = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw OAuthError.invalidResponse
            }
            return tokens
            
        case 400:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Invalid request"
            throw OAuthError.badRequest(errorMessage)
            
        case 401:
            throw OAuthError.unauthorized
            
        case 429:
            throw OAuthError.tooManyRequests
            
        default:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw OAuthError.serverError("Token exchange failed: \(errorMessage)")
        }
    }
    
    // MARK: - User Info
    public func fetchUserInfo() async throws -> [String: Any] {
        guard let accessToken = KeychainHelper.shared.load(for: "access_token") else {
            throw OAuthError.notAuthenticated
        }
        
        guard let url = URL(string: "\(baseURL)/userinfo") else {
            throw OAuthError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw OAuthError.serverError("Invalid response")
            }
            
            switch httpResponse.statusCode {
            case 200:
                guard let userInfo = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw OAuthError.invalidResponse
                }
                
                await MainActor.run {
                    self.userInfo = userInfo
                }
                
                return userInfo
                
            case 401:
                // Token might be expired, try to refresh
                try await refreshAccessToken()
                // Retry with new token
                return try await fetchUserInfo()
                
            case 429:
                throw OAuthError.tooManyRequests
                
            default:
                let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
                throw OAuthError.serverError("Failed to fetch user info: \(errorMessage)")
            }
        } catch let error as URLError {
            throw OAuthError.networkError(error)
        } catch {
            throw error
        }
    }
    
    // MARK: - JWT Decoding
    public func decodeJWT(_ token: String) -> JWTPayload? {
        let segments = token.components(separatedBy: ".")
        guard segments.count > 1 else { return nil }
        
        // Декодируем payload (второй сегмент)
        var base64String = segments[1]
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        
        // Добавляем padding если нужно
        while base64String.count % 4 != 0 {
            base64String += "="
        }
        
        guard let data = Data(base64Encoded: base64String) else { return nil }
        
        do {
            let payload = try JSONDecoder().decode(JWTPayload.self, from: data)
            return payload
        } catch {
            print("JWT decode error: \(error)")
            return nil
        }
    }
    
    // MARK: - Logout & Reset
    public func logout() {
        KeychainHelper.shared.delete(for: "access_token")
        KeychainHelper.shared.delete(for: "refresh_token")
        
        Task { @MainActor in
            isAuthenticated = false
            userInfo = nil
            notificationMessage = "notification.loggedOut".localized
        }
    }
    
    public func reset() {
        // Полный сброс, включая clientId
        logout()
        clientId = nil
        UserDefaults.standard.removeObject(forKey: "oauth_client_id")
    }
    
    // MARK: - Error Handling
    public func handleNetworkError(_ error: Error) -> OAuthError {
        if let oauthError = error as? OAuthError {
            return oauthError
        }
        
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return .networkError(urlError)
            case .cannotConnectToHost, .timedOut:
                return .serverError("Cannot connect to server. Make sure server is running at \(baseURL)")
            default:
                return .serverError(urlError.localizedDescription)
            }
        }
        
        return .serverError(error.localizedDescription)
    }
}

// MARK: - Error Handling
public enum OAuthError: LocalizedError {
    case invalidURL
    case clientNotRegistered
    case serverError(String)
    case invalidResponse
    case notAuthenticated
    case noRefreshToken
    case badRequest(String)
    case unauthorized
    case tooManyRequests
    case networkError(Error)
    
    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "error.invalidURL".localized
        case .clientNotRegistered:
            return "error.clientNotRegistered".localized
        case .serverError(let message):
            return String(format: "error.server".localized, message)
        case .invalidResponse:
            return "error.invalidResponse".localized
        case .notAuthenticated:
            return "error.notAuthenticated".localized
        case .noRefreshToken:
            return "error.noRefreshToken".localized
        case .badRequest(let message):
            return String(format: "error.badRequest".localized, message)
        case .unauthorized:
            return "error.sessionExpired".localized
        case .tooManyRequests:
            return "error.tooManyRequests".localized
        case .networkError:
            return "error.network".localized
        }
    }
}
