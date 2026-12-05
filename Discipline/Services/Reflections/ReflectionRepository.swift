import Foundation
import FirebaseFirestore
import DisciplineCore

/// Private daily mood check-ins ("How's your day?"). Owner-only, never exported.
@MainActor
protocol ReflectionRepository: AnyObject {
    func observeReflections(userId: String) -> AsyncThrowingStream<[DailyReflection], Error>
    func save(_ reflection: DailyReflection) throws
}

@MainActor
final class FirestoreReflectionRepository: ReflectionRepository {
    private let db: Firestore
    private let monitor: SyncMonitor

    init(db: Firestore = Firestore.firestore(), monitor: SyncMonitor) {
        self.db = db
        self.monitor = monitor
    }

    func observeReflections(userId: String) -> AsyncThrowingStream<[DailyReflection], Error> {
        FirestoreSupport.stream(db.collection(Collections.reflections).whereField("userId", isEqualTo: userId), as: DailyReflection.self)
    }

    func save(_ reflection: DailyReflection) throws {
        try FirestoreSupport.set(reflection, at: db.collection(Collections.reflections).document(reflection.id), monitor: monitor)
    }
}

@MainActor
final class DemoReflectionRepository: ReflectionRepository {
    private let collection = DemoCollection<DailyReflection>(fileName: "demo-reflections.json")

    func observeReflections(userId: String) -> AsyncThrowingStream<[DailyReflection], Error> {
        collection.observe { $0.userId == userId }
    }

    func save(_ reflection: DailyReflection) throws {
        try collection.upsert(reflection)
    }
}
