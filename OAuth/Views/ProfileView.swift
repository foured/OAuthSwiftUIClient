//
//  ProfileView.swift
//  OAuth
//
//  Created by Иван Топоров on 01.03.2026.
//

import SwiftUI

struct ProfileView: View {
    @StateObject private var viewModel: ProfileViewModel
    
    init(oauthClient: OAuth21Client) {
        _viewModel = StateObject(wrappedValue: ProfileViewModel(oauthClient: oauthClient))
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Статус токена
                tokenStatusView
                
                // Информация профиля
                if viewModel.isLoadingProfile {
                    ProgressView("profile.loading".localized)
                        .padding()
                } else if let profile = viewModel.profile {
                    profileInfoView(profile)
                } else {
                    emptyProfileView
                }
                
                actionButtons
            }
            .padding()
        }
        .navigationTitle("profile.title".localized)
        .refreshable {
            await viewModel.loadProfile()
        }
        .onAppear {
            Task {
                await viewModel.loadProfile()
                viewModel.startMonitoring()
            }
        }
        .onDisappear {
            viewModel.stopMonitoring()
        }
        .overlay(refreshingOverlay)
    }
    
    private var tokenStatusView: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: viewModel.timeUntilExpiry > 300 ? "lock.shield" :
                        viewModel.timeUntilExpiry > 0 ? "lock.shield.fill" : "exclamationmark.shield")
                .foregroundColor(viewModel.timeUntilExpiry > 300 ? .green :
                                    viewModel.timeUntilExpiry > 0 ? .orange : .red)
                
                Text(viewModel.expiryMessage)
                    .font(.subheadline)
                
                Spacer()
                
                if viewModel.isRefreshing {
                    ProgressView()
                        .scaleEffect(0.8)
                }
            }
            .padding()
            .background(Color(.secondarySystemBackground))
            .cornerRadius(8)
            
            if viewModel.shouldShowExpiryWarning {
                Text("token.expiringSoon".localized)
                    .font(.caption)
                    .foregroundColor(.orange)
            }
        }
    }
    
    private func profileInfoView(_ profile: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("profile.userInfo".localized, systemImage: "person.circle.fill")
                .font(.headline)
                .foregroundColor(.primary)
            
            Divider()
            
            InfoRow(label: "profile.userId".localized, value: profile.sub)
            if let name = profile.name {
                InfoRow(label: "profile.name".localized, value: name)
            }
            if let email = profile.email {
                InfoRow(label: "profile.email".localized, value: email)
            }
            InfoRow(label: "profile.updated".localized, value: profile.formattedUpdatedAt)
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(10)
    }
    
    private var emptyProfileView: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 50))
                .foregroundColor(.gray)
            Text("profile.noData".localized)
                .font(.headline)
                .foregroundColor(.secondary)
            Button("profile.tryAgain".localized) {
                Task {
                    await viewModel.loadProfile()
                }
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }
    
    private var actionButtons: some View {
        HStack(spacing: 16) {
            Button("profile.refreshProfile".localized) {
                Task {
                    await viewModel.loadProfile()
                }
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isLoadingProfile)
            
            Button("profile.refreshToken".localized) {
                Task {
                    await viewModel.refreshToken()
                }
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isRefreshing)
            
            Button("profile.logout".localized) {
                viewModel.logout()
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
        .padding(.top)
    }
    
    private var refreshingOverlay: some View {
        Group {
            if viewModel.isRefreshing {
                ProgressView("token.refreshing".localized)
                    .padding()
                    .background(.ultraThinMaterial)
                    .cornerRadius(10)
            }
        }
    }
}
