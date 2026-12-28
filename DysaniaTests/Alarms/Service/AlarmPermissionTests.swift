import class AlarmKit.AlarmManager
@testable import Dysania
import Foundation
import Testing

struct AlarmPermissionTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))

    @Test(arguments: [(.authorized, true), (.denied, false), (.notDetermined, false)] as [(AlarmManager.AuthorizationState, Bool)])
    func onlyAYesFromTheUserCounts(state: AlarmManager.AuthorizationState, isAllowed: Bool) async throws {
        var ios = AlarmKitClient.unexpected
        ios.authorizationState = { state }
        ios.requestAuthorization = { state }
        let service = app.service(alarmKit: ios)
        #expect(service.isAllowed() == isAllowed)
        #expect(try await service.requestPermission() == isAllowed)
    }

    @Test func aQuestionThatCouldntBeAskedIsntANo() async {
        var ios = AlarmKitClient.unexpected
        ios.requestAuthorization = { throw Broken() }
        let service = app.service(alarmKit: ios)
        await #expect(throws: Broken.self) { try await service.requestPermission() }
    }
}
