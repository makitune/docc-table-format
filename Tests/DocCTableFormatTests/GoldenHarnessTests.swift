import Testing

/// Exercises the golden harness itself with an identity transform.
/// Article: Development-Guide.md「goldenテスト」
@Suite struct GoldenHarnessTests {
    @Test(arguments: Golden.cases("identity"))
    func identity(name: String) throws {
        try Golden.check("identity", name) { $0 }
    }
}
