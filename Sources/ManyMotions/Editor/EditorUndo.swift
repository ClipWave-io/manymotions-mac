import Foundation

@MainActor
final class EditorUndo {
    private weak var manager: UndoManager?
    private var transactionActive = false
    private var transactionGroupOpened = false
    private var observers: [NSObjectProtocol] = []
    var onActionCommitted: ((String) -> Void)?
    /// Mirrors the undo and redo stacks with one token per top-level group, so a caller can tell whether its action is still on top.
    private(set) var undoTokens: [Int] = []
    private(set) var redoTokens: [Int] = []
    private(set) var issuedTokenCount = 0

    func attach(_ manager: UndoManager?) {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        undoTokens = []
        redoTokens = []
        self.manager = manager
        guard let manager else { return }
        let names: [Notification.Name] = [.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: manager, queue: nil) { [weak self, weak manager] _ in
                let topLevel = manager?.groupingLevel == 0
                MainActor.assumeIsolated { self?.trackStackChange(name, topLevel: topLevel) }
            }
        }
    }

    func perform<T>(_ actionName: String, _ work: () throws -> T) rethrows -> T {
        guard let manager, !manager.isUndoing, !manager.isRedoing else {
            return try work()
        }
        guard !transactionActive else { return try work() }

        let initialGroupingLevel = manager.groupingLevel
        // Prevent Foundation from wrapping an explicit editor transaction in an event group.
        let restoresEventGrouping = manager.groupsByEvent && initialGroupingLevel == 0
        if restoresEventGrouping { manager.groupsByEvent = false }
        transactionActive = true
        transactionGroupOpened = false
        defer {
            let groupOpened = transactionGroupOpened
            transactionActive = false
            transactionGroupOpened = false
            if groupOpened {
                manager.setActionName(actionName)
                manager.endUndoGrouping()
                onActionCommitted?(actionName)
            }
            if restoresEventGrouping { manager.groupsByEvent = true }
            assert(manager.groupingLevel == initialGroupingLevel)
        }
        return try work()
    }

    func register<Target: AnyObject>(
        _ actionName: String,
        withTarget target: Target,
        handler: @escaping @MainActor (Target) -> Void
    ) {
        guard let manager, manager.isUndoRegistrationEnabled else { return }
        if !transactionActive, !manager.isUndoing, !manager.isRedoing {
            perform(actionName) { register(actionName, withTarget: target, handler: handler) }
            return
        }
        if transactionActive, !transactionGroupOpened {
            manager.beginUndoGrouping()
            transactionGroupOpened = true
        }
        manager.registerUndo(withTarget: target) { target in handler(target) }
    }

    func withoutRegistration<T>(_ work: () throws -> T) rethrows -> T {
        guard let manager, manager.isUndoRegistrationEnabled else {
            return try work()
        }
        manager.disableUndoRegistration()
        defer { manager.enableUndoRegistration() }
        return try work()
    }

    var isRegistrationEnabled: Bool { manager?.isUndoRegistrationEnabled ?? true }

    private func trackStackChange(_ name: Notification.Name, topLevel: Bool) {
        switch name {
        case .NSUndoManagerDidCloseUndoGroup where topLevel:
            undoTokens.append(issuedTokenCount)
            issuedTokenCount += 1
            redoTokens.removeAll()
        case .NSUndoManagerDidUndoChange:
            if let token = undoTokens.popLast() { redoTokens.append(token) }
        case .NSUndoManagerDidRedoChange:
            if let token = redoTokens.popLast() { undoTokens.append(token) }
        default:
            break
        }
    }

    /// Undoes (or redoes) exactly the actions `tokens` names, and only while they are on top of that stack.
    func stepLatest(tokens: [Int], redo: Bool) -> Bool {
        guard let manager, !tokens.isEmpty,
              (redo ? redoTokens : undoTokens).suffix(tokens.count).elementsEqual(tokens) else { return false }
        for _ in tokens {
            if redo {
                guard manager.canRedo else { return false }
                manager.redo()
            } else {
                guard manager.canUndo else { return false }
                manager.undo()
            }
        }
        return true
    }

    func undoLatest() -> String? {
        guard let manager, manager.canUndo else { return nil }
        let actionName = manager.undoActionName
        manager.undo()
        return actionName
    }

    func removeAllActions<Target: AnyObject>(withTarget target: Target) {
        manager?.removeAllActions(withTarget: target)
    }
}
