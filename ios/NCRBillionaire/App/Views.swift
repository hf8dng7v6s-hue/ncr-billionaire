import SwiftUI
import UIKit

private enum Luxury {
    static let black = Color(red: 0.035, green: 0.033, blue: 0.028)
    static let panel = Color(red: 0.075, green: 0.068, blue: 0.051)
    static let gold = Color(red: 0.82, green: 0.68, blue: 0.40)
    static let cream = Color(red: 0.95, green: 0.93, blue: 0.88)
    static let muted = Color(red: 0.65, green: 0.62, blue: 0.56)
}

private struct MembershipPlan: Identifiable {
    let tier: String
    let price: String
    let description: String
    let benefits: [String]
    var id: String { tier }
}

struct RootView: View {
    @EnvironmentObject private var model: MembershipModel
    @State private var showingNotice = false

    var body: some View {
        Group {
            if model.member == nil {
                AuthenticationView()
            } else {
                TabView {
                    MembershipHomeView().tabItem { Label("Membership", systemImage: "sparkles") }
                    DirectoryView().tabItem { Label("Directory", systemImage: "person.3") }
                    ProfileView().tabItem { Label("Profile", systemImage: "person.crop.circle") }
                    if model.member?.role == "admin" {
                        AdminView().tabItem { Label("Review", systemImage: "checkmark.seal") }
                    }
                }
                .tint(Luxury.gold)
            }
        }
        .background(Luxury.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onChange(of: model.notice) { value in showingNotice = value != nil }
        .alert("NCR BILLIONAIRE", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) { model.error = nil }
        } message: { Text(model.error ?? "") }
        .alert("NCR BILLIONAIRE", isPresented: $showingNotice) {
            Button("CONTINUE", role: .cancel) { model.notice = nil }
        } message: { Text(model.notice ?? "") }
    }
}

struct AuthenticationView: View {
    @EnvironmentObject private var model: MembershipModel
    @State private var creatingAccount = false
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var city = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 25) {
                brand.padding(.top, 26)
                Text(creatingAccount ? "JOIN THE\nCIRCLE." : "WELCOME\nBACK.")
                    .font(.system(size: 46, weight: .regular, design: .serif)).lineSpacing(-5)
                    .foregroundStyle(Luxury.cream)
                Text(creatingAccount ? "Create your private account. Payment and membership review are separate steps." : "Sign in to your private membership account.")
                    .font(.subheadline).foregroundStyle(Luxury.muted).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 15) {
                    if creatingAccount {
                        field("FULL NAME", text: $name, content: .name)
                        field("CITY", text: $city, content: .addressCity)
                    }
                    field("EMAIL ADDRESS", text: $email, content: .emailAddress)
                        .textInputAutocapitalization(.never).keyboardType(.emailAddress)
                    SecureField("PASSWORD", text: $password)
                        .textContentType(creatingAccount ? .newPassword : .password)
                        .textInputAutocapitalization(.never).luxuryField()
                    Button {
                        Task {
                            if creatingAccount { await model.register(name: name, email: email, password: password, city: city) }
                            else { await model.login(email: email, password: password) }
                        }
                    } label: {
                        HStack { Spacer(); Text(model.isBusy ? "PLEASE WAIT" : (creatingAccount ? "CREATE ACCOUNT" : "SIGN IN")); Spacer(); Image(systemName: "arrow.up.right") }
                    }
                    .buttonStyle(GoldButtonStyle()).disabled(model.isBusy)
                }
                HStack(spacing: 4) {
                    Text(creatingAccount ? "Already a member?" : "New to the circle?").foregroundStyle(Luxury.muted)
                    Button(creatingAccount ? "Sign in" : "Create an account") { creatingAccount.toggle() }.foregroundStyle(Luxury.gold)
                }.font(.footnote).padding(.top, 6)
                Spacer(minLength: 24)
            }
            .padding(.horizontal, 25).frame(maxWidth: 560).frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Luxury.black.ignoresSafeArea())
    }
}

struct MembershipHomeView: View {
    @EnvironmentObject private var model: MembershipModel
    @EnvironmentObject private var checkout: RazorpayCoordinator
    private let plans: [MembershipPlan] = [
        MembershipPlan(tier: "GOLD", price: "₹25,000", description: "Your entry into a more exclusive circle.", benefits: ["A distinguished member profile", "Access to the private directory", "Digital membership credential"]),
        MembershipPlan(tier: "PLATINUM", price: "₹1,00,000", description: "A considered membership for a wider horizon.", benefits: ["Every Gold membership benefit", "Platinum profile distinction", "Priority community access"])
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 25) {
                    brand.padding(.top, 14)
                    VStack(alignment: .leading, spacing: -7) {
                        Text("BEYOND")
                        Text("ORDINARY.").italic().foregroundStyle(Luxury.gold)
                    }
                    .font(.system(size: 48, weight: .regular, design: .serif))
                    Text("A private circle shaped by ambition, presence and a taste for the exceptional.")
                        .font(.subheadline).foregroundStyle(Luxury.muted)
                    if let membership = model.membership { membershipStatus(membership) }
                    VStack(alignment: .leading, spacing: 12) {
                        eyebrow("CHOOSE YOUR MEMBERSHIP")
                        ForEach(plans) { plan in
                            planCard(plan)
                        }
                    }
                    Text("Payment confirmation and administrator review are required. Payment alone does not confer verified status.")
                        .font(.caption2).foregroundStyle(Luxury.muted)
                }
                .padding(22).padding(.bottom, 22)
            }
            .background(Luxury.black)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func membershipStatus(_ value: Membership) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            eyebrow("MEMBERSHIP STATUS")
            HStack { Text(value.tier).font(.system(size: 20, weight: .regular, design: .serif)); Spacer(); Text(value.status == "verified" ? "VERIFIED" : "IN REVIEW").font(.caption2).tracking(1.2).foregroundStyle(Luxury.gold) }
            Text(value.status == "verified" ? "Reviewed by the membership team" : "Membership review is pending")
                .font(.caption).foregroundStyle(Luxury.muted)
        }.luxuryCard()
    }

    private func planCard(_ plan: MembershipPlan) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack { Text(plan.tier).font(.system(size: 22, design: .serif)); Spacer(); Text(plan.price).font(.title3).foregroundStyle(Luxury.gold) }
            Text(plan.description).font(.caption).foregroundStyle(Luxury.muted)
            ForEach(plan.benefits, id: \.self) { item in Label(item, systemImage: "plus").font(.caption).foregroundStyle(Luxury.cream) }
            Button {
                Task { await model.beginCheckout(tier: plan.tier, checkout: checkout) }
            } label: { HStack { Spacer(); Text("SELECT \(plan.tier)"); Spacer(); Image(systemName: "arrow.up.right") } }
                .buttonStyle(GoldButtonStyle()).disabled(model.isBusy)
        }.luxuryCard()
    }
}

struct DirectoryView: View {
    @EnvironmentObject private var model: MembershipModel
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    eyebrow("THE MEMBER DIRECTORY")
                    VStack(alignment: .leading, spacing: -5) {
                        Text("RECOGNISE")
                        Text("YOUR PEOPLE.").italic().foregroundStyle(Luxury.gold)
                    }
                    .font(.system(size: 40, weight: .regular, design: .serif))
                    Text("Only verified members who opt in to public visibility are listed.")
                        .font(.subheadline).foregroundStyle(Luxury.muted)
                    if model.directory.isEmpty {
                        Text("No public profiles are available yet.").font(.subheadline).foregroundStyle(Luxury.muted).luxuryCard()
                    } else {
                        ForEach(model.directory) { person in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack { Text(person.name).font(.system(size: 19, weight: .regular, design: .serif)); Spacer(); Image(systemName: "checkmark.seal.fill").foregroundStyle(Luxury.gold) }
                                Text(person.city.uppercased() + " · VERIFIED MEMBER").font(.caption2).tracking(1).foregroundStyle(Luxury.gold)
                                if !person.bio.isEmpty { Text(person.bio).font(.caption).foregroundStyle(Luxury.muted) }
                            }.luxuryCard()
                        }
                    }
                }.padding(22)
            }.background(Luxury.black).task { await model.loadDirectory() }
                .navigationTitle("Directory").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject private var model: MembershipModel
    @State private var city = ""
    @State private var bio = ""
    @State private var directoryOptIn = false
    var body: some View {
        NavigationStack {
            Form {
                Section("MEMBER") {
                    LabeledContent("Name", value: model.member?.name ?? "")
                    LabeledContent("Email", value: model.member?.email ?? "")
                    LabeledContent("Status", value: model.membership?.status == "verified" ? "Verified" : "Not verified")
                }
                Section("PUBLIC PROFILE") {
                    TextField("City", text: $city)
                    TextField("About you", text: $bio, axis: .vertical).lineLimit(3...5)
                    Toggle("Show my profile in the public directory after verification", isOn: $directoryOptIn).tint(Luxury.gold)
                    Button("SAVE PROFILE") { Task { await model.saveProfile(city: city, bio: bio, directoryOptIn: directoryOptIn) } }
                        .foregroundStyle(Luxury.gold).disabled(model.isBusy)
                }
                if model.member?.role == "admin" { NavigationLink("Membership review", destination: AdminView()) }
                Section { Button("SIGN OUT", role: .destructive) { Task { await model.logout() } } }
            }
            .scrollContentBackground(.hidden).background(Luxury.black)
            .navigationTitle("Your Profile").navigationBarTitleDisplayMode(.inline)
            .onAppear { city = model.member?.city ?? ""; bio = model.member?.bio ?? ""; directoryOptIn = model.member?.directoryOptIn ?? false }
        }
    }
}

struct AdminView: View {
    @EnvironmentObject private var model: MembershipModel
    var body: some View {
        NavigationStack {
            List(model.adminMemberships) { item in
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text(item.fullName).font(.headline); Spacer(); Text(item.tier).foregroundStyle(Luxury.gold) }
                    Text(item.email + " · " + (item.city.isEmpty ? "NCR" : item.city)).font(.caption).foregroundStyle(Luxury.muted)
                    Text(item.status.replacingOccurrences(of: "_", with: " ").uppercased()).font(.caption2).tracking(1)
                    if item.status == "paid_pending_review" {
                        HStack {
                            Button("VERIFY") { Task { await model.review(item, status: "verified") } }.tint(Luxury.gold)
                            Button("DECLINE", role: .destructive) { Task { await model.review(item, status: "rejected") } }
                        }.buttonStyle(.bordered)
                    }
                }.padding(.vertical, 5).listRowBackground(Luxury.panel)
            }
            .scrollContentBackground(.hidden).background(Luxury.black)
            .navigationTitle("Membership Review").task { await model.loadAdmin() }
        }
    }
}

private var brand: some View {
    HStack(spacing: 10) {
        Text("N").font(.system(size: 25, design: .serif)).foregroundStyle(Luxury.gold)
            .frame(width: 38, height: 38).overlay(Rectangle().stroke(Luxury.gold.opacity(0.65), lineWidth: 1))
        VStack(alignment: .leading, spacing: 1) {
            Text("NCR"); Text("BILLIONAIRE").foregroundStyle(Luxury.gold)
        }.font(.system(size: 9, weight: .medium)).tracking(1.8)
    }
}
private func eyebrow(_ title: String) -> some View { Text(title).font(.system(size: 9, weight: .medium)).tracking(2).foregroundStyle(Luxury.gold) }
private func field(_ title: String, text: Binding<String>, content: UITextContentType) -> some View {
    VStack(alignment: .leading, spacing: 7) {
        eyebrow(title)
        TextField(title, text: text).textContentType(content).luxuryField()
    }
}
private extension View {
    func luxuryCard() -> some View { padding(17).frame(maxWidth: .infinity, alignment: .leading).background(Luxury.panel).overlay(Rectangle().stroke(Luxury.gold.opacity(0.28), lineWidth: 1)) }
    func luxuryField() -> some View { padding(13).background(Luxury.panel).overlay(Rectangle().stroke(Luxury.gold.opacity(0.30), lineWidth: 1)) }
}
private struct GoldButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 10, weight: .semibold)).tracking(1.3)
            .padding(.horizontal, 15).frame(minHeight: 48).foregroundStyle(Luxury.black)
            .background(configuration.isPressed ? Luxury.gold.opacity(0.78) : Luxury.gold)
    }
}
