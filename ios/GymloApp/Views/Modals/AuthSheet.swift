import SwiftUI
import UIKit

struct AuthSheet: View {
    private enum AuthMode: String, CaseIterable, Identifiable {
        case register = "Create Account"
        case login = "Log In"

        var id: String { rawValue }
    }

    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var mode: AuthMode = .login
    @State private var name: String = ""
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var isSubmitting: Bool = false
    @State private var isLoggingOut: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopyLink: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                palette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        if let user = appState.currentUser {
                            loggedInContent(user: user)
                        } else {
                            loggedOutContent
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(appState.currentUser != nil ? "My Account" : mode.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accent)
                }
            }
        }
        .onAppear {
            mode = appState.isFirstSetup ? .register : .login
        }
        .onDisappear {
            copyResetTask?.cancel()
        }
    }

    // MARK: - Logged-In View

    private func loggedInContent(user: UserSummary) -> some View {
        VStack(spacing: 16) {
            // Profile Card
            HStack(spacing: 14) {
                Text(user.initial)
                    .font(.system(size: 22, weight: .black))
                    .foregroundStyle(palette.accentForeground)
                    .frame(width: 54, height: 54)
                    .background(palette.accent)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(user.name)
                            .font(.system(size: 17, weight: .black))
                            .foregroundStyle(palette.foreground)
                            .lineLimit(1)

                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(palette.emerald)
                    }

                    Text(user.email ?? "Signed in")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.mutedForeground)
                        .lineLimit(1)
                }

                Spacer()
            }
            .gymloCard(cornerRadius: 16, padding: 16)

            // Share with Friends Card
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text("Share with Friends")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.foreground)
                }

                Text("Send the Gymlo app link so friends can track workouts, log sets, and import your routines.")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.mutedForeground)

                Text(GymloConstants.appBaseURL)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.mutedForeground)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.background)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )

                Button {
                    copyAppLink()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: didCopyLink ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 13, weight: .bold))
                        Text(didCopyLink ? "Link Copied!" : "Copy App Link")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(didCopyLink ? Color.white : palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(didCopyLink ? palette.emerald : palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .gymloCard(cornerRadius: 16, padding: 16)

            // Log Out Button
            Button {
                Task {
                    isLoggingOut = true
                    await appState.logout()
                    isLoggingOut = false
                    dismiss()
                }
            } label: {
                HStack(spacing: 8) {
                    if isLoggingOut {
                        ProgressView()
                            .tint(palette.destructive)
                            .scaleEffect(0.85)
                    } else {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 14, weight: .bold))
                    }
                    Text("Log Out")
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(palette.destructive)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(palette.destructive.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.destructive, lineWidth: 1.5)
                )
            }
            .buttonStyle(.plain)
            .disabled(isLoggingOut)
        }
    }

    // MARK: - Logged-Out View

    private var loggedOutContent: some View {
        VStack(spacing: 16) {
            // Segmented Picker
            HStack(spacing: 4) {
                ForEach(AuthMode.allCases) { item in
                    let isSelected = mode == item
                    Button {
                        mode = item
                        errorMessage = nil
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedForeground)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(isSelected ? palette.accent : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(palette.secondary)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )

            // First-Setup Banner
            if appState.isFirstSetup && mode == .register {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.emerald)
                        .padding(.top, 1)

                    Text("Primary Account Setup: Creating your account now will securely lock in all your existing routines, workouts, sets, and PRs.")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.emerald)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.emerald.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.emerald.opacity(0.45), lineWidth: 1)
                )
            }

            // Error Banner
            if let errorMessage, !errorMessage.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.destructive)
                        .padding(.top, 1)
                    Text(errorMessage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.destructive)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.destructive.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.destructive.opacity(0.45), lineWidth: 1)
                )
            }

            // Form Card
            VStack(alignment: .leading, spacing: 14) {
                if mode == .register {
                    VStack(alignment: .leading, spacing: 6) {
                        fieldLabel("Name")
                        TextField("Your name", text: $name)
                            .textContentType(.name)
                            .autocorrectionDisabled(true)
                            .font(.system(size: 15))
                            .foregroundStyle(palette.foreground)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .background(palette.input)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    fieldLabel("Email")
                    TextField("you@example.com", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .textContentType(.emailAddress)
                        .font(.system(size: 15))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(palette.input)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }

                VStack(alignment: .leading, spacing: 6) {
                    fieldLabel("Password")
                    SecureField("Minimum 6 characters", text: $password)
                        .textContentType(mode == .register ? .newPassword : .password)
                        .font(.system(size: 15))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(palette.input)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }

                Button {
                    submitAuth()
                } label: {
                    HStack(spacing: 8) {
                        if isSubmitting {
                            ProgressView()
                                .tint(palette.accentForeground)
                                .scaleEffect(0.85)
                        }
                        Text(
                            isSubmitting
                                ? (mode == .register ? "Creating Account..." : "Logging In...")
                                : mode.rawValue
                        )
                        .font(.system(size: 15, weight: .black))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .opacity(isSubmitting ? 0.7 : 1.0)
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
                .padding(.top, 4)
            }
            .gymloCard(cornerRadius: 16, padding: 16)
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(palette.mutedForeground)
    }

    // MARK: - Actions

    private func copyAppLink() {
        UIPasteboard.general.string = GymloConstants.appBaseURL
        didCopyLink = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if !Task.isCancelled {
                didCopyLink = false
            }
        }
    }

    private func submitAuth() {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedEmail.isEmpty, trimmedEmail.contains("@") else {
            errorMessage = "Please enter a valid email address."
            return
        }
        guard password.count >= 6 else {
            errorMessage = "Password must be at least 6 characters."
            return
        }

        errorMessage = nil
        isSubmitting = true

        Task {
            defer { isSubmitting = false }
            do {
                let user: UserSummary
                switch mode {
                case .register:
                    user = try await APIClient.shared.register(
                        email: trimmedEmail,
                        password: password,
                        name: trimmedName.isEmpty ? nil : trimmedName
                    )
                case .login:
                    user = try await APIClient.shared.login(
                        email: trimmedEmail,
                        password: password
                    )
                }
                await appState.handleAuthSuccess(user: user)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
