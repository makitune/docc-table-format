import Testing

/// Exercises the golden harness itself with an identity transform.
@Suite struct GoldenHarnessTests {
    @Test(arguments: Golden.cases("identity"))
    func identity(name: String) throws {
        try Golden.check("identity", name) { $0 }
    }
}
