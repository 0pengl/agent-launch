import CodexHelperCore
import Foundation
import Testing

struct TaskResultEncodingTests {
    @Test
    func encodesNilErrorCodeAsStableNullField() throws {
        let data = try JSONEncoder().encode(TaskResult(exitCode: 0, standardOutput: "ok"))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(object["status"] as? String == "success")
        #expect(object["exitCode"] as? Int == 0)
        #expect(object.keys.contains("errorCode"))
        #expect(object["errorCode"] is NSNull)
    }
}
