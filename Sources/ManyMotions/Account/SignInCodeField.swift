import SwiftUI

/// Shown while the browser hand-off is pending; accepts the code the connect page shows when the app did not open.
struct SignInCodeField: View {
    @Bindable var account: AccountService
    @State private var code = ""

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xs) {
            Text(L10n.string("Finish signing in in your browser. If ManyMotions didn’t open, paste the code here."))
                .font(.system(size: AppTheme.FontSize.sm))
                .foregroundStyle(AppTheme.Text.tertiaryColor)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: AppTheme.Spacing.xs) {
                SecureField(L10n.string("Code"), text: $code)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(submit)
                Button(L10n.string("Connect"), action: submit)
                    .buttonStyle(.capsule(.secondary, size: .regular))
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(L10n.string("Cancel")) { account.cancelSignIn() }
                    .buttonStyle(.capsule(.secondary, size: .regular))
            }
        }
    }

    private func submit() {
        account.signIn(withCode: code)
        code = ""
    }
}
