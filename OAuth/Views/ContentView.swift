//
//  ContentView.swift
//  OAuth
//
//  Created by Иван Топоров on 01.03.2026.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var oauthClient = OAuth21Client()
    
    @State private var showingNotification = false
    @State private var username = ""
    @State private var password = ""
    @State private var clientName = "Demo iOS App"
    @State private var isLoading = false
    @State private var currentStep = 0 // 0: начальный, 1: клиент зарегистрирован, 2: пользователь зарегистрирован, 3: аутентифицирован
    
    var body: some View {
        NavigationView {
            Group {
                if oauthClient.isAuthenticated {
                    ProfileView(oauthClient: oauthClient)
                } else {
                    AuthenticationView(
                        oauthClient: oauthClient,
                        username: $username,
                        password: $password,
                        currentStep: $currentStep,
                        clientName: clientName,
                        isLoading: isLoading,
                        onRegisterClient: { await registerClient() },
                        onRegisterUser: { await registerUser() },
                        onAuthenticate: { await authenticate() }
                    )
                }
            }
            .navigationTitle("OAuth 2.1")
            .toolbar {
                if !oauthClient.isAuthenticated && currentStep > 0 {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("auth.reset".localized) {
                            resetFlow()
                        }
                        .font(.caption)
                        .foregroundColor(.red)
                    }
                }
            }
            .overlay(loadingOverlay)
            .overlay(notificationOverlay)
            .alert("error.title".localized, isPresented: .constant(oauthClient.errorMessage != nil)) {
                Button("error.ok".localized) { oauthClient.errorMessage = nil }
            } message: {
                Text(oauthClient.errorMessage ?? "error.unknown".localized)
            }
        }
        .task {
            // Проверяем статус аутентификации при запуске
            await oauthClient.checkAuthenticationStatus()
            
            // Восстанавливаем clientId если есть
            if let savedClientId = UserDefaults.standard.string(forKey: "oauth_client_id") {
                oauthClient.clientId = savedClientId
                currentStep = 1
            }
        }
    }
    
    private var loadingOverlay: some View {
        Group {
            if isLoading {
                ZStack {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                    
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.5)
                            .tint(.white)
                        
                        Text("processing".localized)
                            .font(.headline)
                            .foregroundColor(.white)
                    }
                    .padding(30)
                    .background(.ultraThinMaterial)
                    .cornerRadius(15)
                }
            }
        }
    }
    
    private var notificationOverlay: some View {
        Group {
            if let message = oauthClient.notificationMessage {
                VStack {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text(message)
                            .font(.subheadline)
                            .foregroundColor(.primary)
                        Spacer()
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(10)
                    .padding()
                    .transition(.move(edge: .top).combined(with: .opacity))
                    
                    Spacer()
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        withAnimation {
                            oauthClient.notificationMessage = nil
                        }
                    }
                }
            }
        }
    }
    
    private func registerClient() async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            try await oauthClient.registerClient(clientName: clientName)
            await MainActor.run {
                oauthClient.errorMessage = nil
                oauthClient.notificationMessage = "notification.clientRegistered".localized
                currentStep = 1
            }
        } catch {
            let handledError = oauthClient.handleNetworkError(error)
            await MainActor.run {
                oauthClient.errorMessage = handledError.errorDescription
            }
        }
    }
    
    private func registerUser() async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            try await oauthClient.registerUser(username: username, password: password)
            await MainActor.run {
                oauthClient.errorMessage = nil
                oauthClient.notificationMessage = "notification.userRegistered".localized
                currentStep = 2
            }
        } catch {
            let handledError = oauthClient.handleNetworkError(error)
            await MainActor.run {
                oauthClient.errorMessage = handledError.errorDescription
            }
        }
    }
    
    private func authenticate() async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            _ = try await oauthClient.authenticate(username: username, password: password)
            await MainActor.run {
                oauthClient.errorMessage = nil
                currentStep = 3
            }
        } catch {
            let handledError = oauthClient.handleNetworkError(error)
            await MainActor.run {
                oauthClient.errorMessage = handledError.errorDescription
            }
        }
    }
    
    private func resetFlow() {
        currentStep = 0
        username = ""
        password = ""
        oauthClient.reset()
        oauthClient.notificationMessage = nil
    }
}
