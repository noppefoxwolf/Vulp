import Foundation

actor AssetDataResultCache {
    private struct FailureEntry {
        let error: any Error
        let recordedAt: Date
        let insertionOrder: UInt64
    }

    private let dataCache: any AssetDataCache
    private let maxFailureCount: Int
    private let failureMaxAge: TimeInterval
    private var failures: [String: FailureEntry] = [:]
    private var nextInsertionOrder: UInt64 = 0

    init(
        dataCache: any AssetDataCache,
        maxFailureCount: Int = 512,
        failureMaxAge: TimeInterval = 300
    ) {
        self.dataCache = dataCache
        self.maxFailureCount = max(0, maxFailureCount)
        self.failureMaxAge = max(0, failureMaxAge)
    }

    func fileURL(forKey key: String) async -> URL? {
        let url = await dataCache.fileURL(forKey: key)
        if url != nil {
            failures.removeValue(forKey: key)
        }
        return url
    }

    func failure(forKey key: String, now: Date = Date()) -> (any Error)? {
        guard let entry = failures[key] else { return nil }
        if now.timeIntervalSince(entry.recordedAt) > failureMaxAge {
            failures.removeValue(forKey: key)
            return nil
        }
        return entry.error
    }

    func insert(_ data: Data, forKey key: String) async -> URL? {
        let url = await dataCache.insert(data, forKey: key)
        failures.removeValue(forKey: key)
        return url
    }

    func insertFailure(_ error: any Error, forKey key: String, now: Date = Date()) {
        guard maxFailureCount > 0 else { return }
        failures.removeValue(forKey: key)
        pruneExpiredFailures(now: now)
        while failures.count >= maxFailureCount,
              let oldestKey = failures.min(by: { $0.value.insertionOrder < $1.value.insertionOrder })?.key {
            failures.removeValue(forKey: oldestKey)
        }
        nextInsertionOrder &+= 1
        failures[key] = FailureEntry(error: error, recordedAt: now, insertionOrder: nextInsertionOrder)
    }

    func removeFailure(forKey key: String) {
        failures.removeValue(forKey: key)
    }

    func removeAll() async {
        await dataCache.removeAllData()
        failures.removeAll()
    }

    private func pruneExpiredFailures(now: Date) {
        failures = failures.filter { now.timeIntervalSince($0.value.recordedAt) <= failureMaxAge }
    }
}
