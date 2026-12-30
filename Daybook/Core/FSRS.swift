import Foundation

/// Планировщик повторений FSRS-6 с параметрами по умолчанию.
/// Формулы и шаги совпадают с открытой реализацией py-fsrs 6.3 (лицензия MIT), без случайного разброса интервалов.
struct FSRS {
    static let w: [Double] = [0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796,
                              1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542]
    static let learningSteps: [TimeInterval] = [60, 600]
    static let relearningSteps: [TimeInterval] = [600]
    static let day: TimeInterval = 86_400

    var retention = 0.9
    var maximumInterval = 3650.0

    private var w: [Double] { Self.w }
    private var decay: Double { -Self.w[20] }
    private var factor: Double { pow(0.9, 1 / decay) - 1 }

    func retrievability(_ card: Card, at now: Date) -> Double {
        guard let last = card.last, let s = card.stability else { return 0 }
        return pow(1 + factor * max(0, elapsedDays(from: last, to: now)) / s, decay)
    }

    func review(_ old: Card, _ rating: Rating, at now: Date) -> Card {
        var card = old
        let g = Double(rating.rawValue)
        let days = card.last.map { elapsedDays(from: $0, to: now) }

        if let s = card.stability, let d = card.difficulty {
            if let days, days < 1 {
                card.stability = shortTerm(s, g)
            } else {
                card.stability = nextStability(d, s, retrievability(card, at: now), rating)
            }
            card.difficulty = nextDifficulty(d, g)
        } else {
            card.stability = max(w[rating.rawValue - 1], 0.001)
            card.difficulty = clampD(initialDifficulty(g))
        }

        var interval: TimeInterval
        switch card.state {
        case .review:
            if rating == .again {
                card.state = .relearning
                card.step = 0
                card.lapses += 1
                interval = Self.relearningSteps[0]
            } else {
                interval = daysInterval(card.stability!)
            }
        case .learning, .relearning:
            let steps = card.state == .learning ? Self.learningSteps : Self.relearningSteps
            let step = card.step ?? 0
            switch rating {
            case .again:
                card.step = 0
                interval = steps[0]
            case .hard:
                if step == 0 && steps.count == 1 { interval = steps[0] * 1.5 }
                else if step == 0 { interval = (steps[0] + steps[1]) / 2 }
                else { interval = steps[min(step, steps.count - 1)] }
            case .good where step + 1 < steps.count:
                card.step = step + 1
                interval = steps[step + 1]
            case .good, .easy:
                card.state = .review
                card.step = nil
                interval = daysInterval(card.stability!)
            }
        }
        card.reps += 1
        card.last = now
        card.due = now.addingTimeInterval(interval)
        return card
    }

    private func elapsedDays(from a: Date, to b: Date) -> Double {
        (b.timeIntervalSince(a) / Self.day).rounded(.down)
    }
    private func daysInterval(_ s: Double) -> TimeInterval {
        let i = (s / factor * (pow(retention, 1 / decay) - 1)).rounded(.toNearestOrEven)
        return min(max(i, 1), maximumInterval) * Self.day
    }
    private func initialDifficulty(_ g: Double) -> Double { w[4] - exp(w[5] * (g - 1)) + 1 }
    private func clampD(_ d: Double) -> Double { min(max(d, 1), 10) }
    private func shortTerm(_ s: Double, _ g: Double) -> Double {
        var inc = exp(w[17] * (g - 3 + w[18])) * pow(s, -w[19])
        if g >= 2 { inc = max(inc, 1) }
        return max(s * inc, 0.001)
    }
    private func nextDifficulty(_ d: Double, _ g: Double) -> Double {
        let delta = -(w[6] * (g - 3))
        return clampD(w[7] * initialDifficulty(4) + (1 - w[7]) * (d + (10 - d) * delta / 9))
    }
    private func nextStability(_ d: Double, _ s: Double, _ r: Double, _ rating: Rating) -> Double {
        if rating == .again {
            let long = w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp((1 - r) * w[14])
            return max(min(long, s / exp(w[17] * w[18])), 0.001)
        }
        let hard = rating == .hard ? w[15] : 1
        let easy = rating == .easy ? w[16] : 1
        return max(s * (1 + exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp((1 - r) * w[10]) - 1) * hard * easy), 0.001)
    }
}

extension TimeInterval {
    /// Подпись под кнопкой оценки: «10 мин», «3 дн», «2 мес».
    var shortLabel: String {
        let days = self / 86_400
        if self < 3600 { return "\(max(1, Int((self / 60).rounded()))) мин" }
        if days < 1 { return "\(Int((self / 3600).rounded())) ч" }
        if days < 30 { return "\(Int(days.rounded())) дн" }
        if days < 365 { return "\(Int((days / 30.4).rounded())) мес" }
        return String(format: "%.1f г", days / 365).replacingOccurrences(of: ".", with: ",")
    }
}
