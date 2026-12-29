import BankSigning

/// The adapter of `SampleDraw`: the system's random numbers, which nobody can foresee.
public struct SystemDraw: SampleDraw {
    public init() {}
    public func order(of count: Int) -> [Int] { (0..<count).shuffled() }
}
