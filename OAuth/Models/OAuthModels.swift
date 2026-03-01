//
//  OAuthModels.swift
//  OAuth
//
//  Created by Иван Топоров on 01.03.2026.
//

import Foundation

struct TokenResponse: Codable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Int
    let token_type: String
}

struct UserProfile: Codable {
    let sub: String
    let name: String?
    let email: String?
    let updated_at: Int?
    
    var formattedUpdatedAt: String {
        guard let updatedAt = updated_at else { return "N/A" }
        let date = Date(timeIntervalSince1970: TimeInterval(updatedAt))
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

struct JWTHeader: Codable {
    let alg: String
    let typ: String?
}

public struct JWTPayload: Codable {
    public let sub: String
    public let exp: Int
    public let iat: Int
    public let client_id: String?
    public let scope: String?
    
    public var expiresAt: Date {
        Date(timeIntervalSince1970: TimeInterval(exp))
    }
    
    public var timeRemaining: TimeInterval {
        expiresAt.timeIntervalSince(Date())
    }
    
    public var isExpired: Bool {
        timeRemaining <= 0
    }
    
    public init(sub: String, exp: Int, iat: Int, client_id: String?, scope: String?) {
        self.sub = sub
        self.exp = exp
        self.iat = iat
        self.client_id = client_id
        self.scope = scope
    }
    
    var formattedExpiry: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: expiresAt, relativeTo: Date())
    }
}
