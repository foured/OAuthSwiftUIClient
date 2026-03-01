//
//  AuthenticationView.swift
//  OAuth
//
//  Created by Иван Топоров on 01.03.2026.
//

import SwiftUI

struct AuthenticationView: View {
    @ObservedObject var oauthClient: OAuth21Client
    @Binding var username: String
    @Binding var password: String
    @Binding var currentStep: Int
    let clientName: String
    let isLoading: Bool
    let onRegisterClient: () async -> Void
    let onRegisterUser: () async -> Void
    let onAuthenticate: () async -> Void
    
    private var isValidCredentials: Bool {
        !username.isEmpty && !password.isEmpty
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 25) {
                headerView
                
                inputFieldsView
                
                stepsView
                
                if currentStep > 0 {
                    progressIndicator
                }
            }
            .padding(.bottom, 20)
        }
    }
    
    private var headerView: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.system(size: 70))
                .foregroundColor(.blue)
            
            Text("auth.secure".localized)
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("auth.oauth".localized)
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .padding(.top, 20)
    }
    
    private var inputFieldsView: some View {
        VStack(spacing: 16) {
            TextField("auth.username".localized, text: $username)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .disabled(isLoading)
            
            SecureField("auth.password".localized, text: $password)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .disabled(isLoading)
        }
        .padding(.horizontal)
    }
    
    private var stepsView: some View {
        VStack(spacing: 15) {
            if currentStep < 1 {
                clientRegistrationButton
            }
            
            if currentStep >= 1 {
                userRegistrationButton
            }
            
            if currentStep >= 2 {
                authenticationButton
            }
        }
        .padding()
    }
    
    private var clientRegistrationButton: some View {
        Button(action: { Task { await onRegisterClient() } }) {
            HStack {
                Image(systemName: "person.badge.plus")
                Text("auth.registerClient".localized)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(isValidCredentials ? Color.blue : Color.gray)
            .foregroundColor(.white)
            .cornerRadius(10)
        }
        .disabled(!isValidCredentials || isLoading)
    }
    
    private var userRegistrationButton: some View {
        Button(action: { Task { await onRegisterUser() } }) {
            HStack {
                Image(systemName: "person.crop.circle.badge.plus")
                Text("auth.registerUser".localized)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(isValidCredentials ? Color.green : Color.gray)
            .foregroundColor(.white)
            .cornerRadius(10)
        }
        .disabled(!isValidCredentials || isLoading)
    }
    
    private var authenticationButton: some View {
        Button(action: { Task { await onAuthenticate() } }) {
            HStack {
                Image(systemName: "lock.open.fill")
                Text(currentStep == 2 ? "step.complete".localized : "auth.signIn".localized)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(isValidCredentials ? Color.orange : Color.gray)
            .foregroundColor(.white)
            .cornerRadius(10)
        }
        .disabled(!isValidCredentials || isLoading)
    }
    
    private var progressIndicator: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("auth.progress".localized)
                .font(.caption)
                .foregroundColor(.secondary)
            
            HStack {
                ForEach(0..<3) { step in
                    Circle()
                        .fill(step < currentStep ? Color.green : (step == currentStep ? Color.blue : Color.gray.opacity(0.3)))
                        .frame(width: 30, height: 30)
                        .overlay(
                            Text(["1", "2", "3"][step])
                                .font(.caption)
                                .foregroundColor(.white)
                        )
                    
                    if step < 2 {
                        Rectangle()
                            .fill(step + 1 < currentStep ? Color.green : Color.gray.opacity(0.3))
                            .frame(height: 2)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            
            HStack {
                Text("step.clientLabel".localized)
                    .font(.caption2)
                Spacer()
                Text("step.userLabel".localized)
                    .font(.caption2)
                Spacer()
                Text("step.authLabel".localized)
                    .font(.caption2)
            }
            .padding(.horizontal, 5)
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(10)
        .padding(.horizontal)
    }
}
