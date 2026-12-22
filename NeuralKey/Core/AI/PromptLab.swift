#if DEBUG
import Foundation

/// Debug only (`-NKPromptLab YES`, test98): sends sample messages through the rewrite prompt
/// (and any variants being tried) and logs every option with its token use, to judge quality.
enum PromptLab {
    static func runIfAsked() {
        guard UserDefaults.standard.bool(forKey: "NKPromptLab") else { return }
        Task.detached { await run() }
    }

    private static let samples: [String] = [
        "hey how r u wanna meet tmrw",
        "sorry i cant come today my mom is sick i will tell u later",
        "i need the report by friday otherwise we will miss deadline pls send asap",
        "thanks for the gift i really loved it you are best",
        "can u tell me price of this phone and is delivery free",
        "I am writing to inform you that I will be unable to attend the meeting tomorrow due to personal reasons.",
        "bro the game last night was crazy we should play again this weekend",
        "Hi sir, I applied for the job last week but did not hear back. I want to know if the position is still open and if you need anything else from me.",
        "yaar kal mil sakte hain kya, mujhe kuch baat karni hai",
    ]

    private static let tones: [RewriteTone] = [
        .improve, .rephrase, .tone(.professional), .tone(.friendly), .tone(.humanize),
    ]

    private static let variants = ["current"]

    private static func run() async {
        // The key comes from Remote Config a moment after launch.
        for _ in 0..<40 where AIConfiguration.Gemini.apiKey == nil {
            try? await Task.sleep(for: .milliseconds(500))
        }
        // Which key (its first 4 characters and length only) and model answer.
        NSLog("PromptLab|key|%@|model=%@", AIConfiguration.Gemini.apiKeySummary, AIConfiguration.Gemini.model)
        await MainActor.run { AdDebugLog.note("PromptLab", "started") }
        var jobs: [Job] = []
        for variant in variants {
            for index in samples.indices {
                for tone in tones { jobs.append(Job(variant: variant, index: index, tone: tone)) }
            }
        }
        var totals: [String: (input: Int, output: Int, count: Int)] = [:]
        // `-NKPromptLabParallel N`: N requests at once with no pause, to test the key's rate
        // limit. Otherwise one at a time, about 20 a minute (the limit is shared with real users).
        let parallel = UserDefaults.standard.integer(forKey: "NKPromptLabParallel")
        if parallel > 1 {
            await withTaskGroup(of: (String, Int, Int)?.self) { group in
                var next = min(parallel, jobs.count)
                for job in jobs[0..<next] {
                    group.addTask { await work(job, retries: false) }
                }
                for await result in group {
                    if let (variant, input, output) = result {
                        let old = totals[variant] ?? (0, 0, 0)
                        totals[variant] = (old.input + input, old.output + output, old.count + 1)
                    }
                    if next < jobs.count {
                        let job = jobs[next]
                        next += 1
                        group.addTask { await work(job, retries: false) }
                    }
                }
            }
        } else {
            for job in jobs {
                if let (variant, input, output) = await work(job) {
                    let old = totals[variant] ?? (0, 0, 0)
                    totals[variant] = (old.input + input, old.output + output, old.count + 1)
                }
                try? await Task.sleep(for: .seconds(3))
            }
        }
        for variant in variants {
            let total = totals[variant] ?? (0, 0, 0)
            NSLog("PromptLab|total|%@|requests=%d input=%d output=%d", variant, total.count, total.input, total.output)
        }
        await MainActor.run { AdDebugLog.note("PromptLab", "done") }
    }

    private struct Job: Sendable {
        let variant: String
        let index: Int
        let tone: RewriteTone
    }

    private static func work(_ job: Job, retries: Bool = true) async -> (String, Int, Int)? {
        let instruction = prompt(job.variant, tone: job.tone)
        do {
            // The main model only (no fallbacks), waiting out the per-minute limit.
            let client = GeminiClient(model: AIConfiguration.Gemini.model)
            var attempt = 0
            var reply: GeminiClient.Reply
            while true {
                do {
                    reply = try await client.reply(
                        systemInstruction: instruction, userText: samples[job.index], responseSchema: RewritePrompt.responseSchema
                    )
                    break
                } catch GeminiClient.GeminiError.badStatus(let status, _) where retries && (status == 429 || status == 503) && attempt < 4 {
                    attempt += 1
                    try? await Task.sleep(for: .seconds(20))
                }
            }
            let options = RewritePrompt.options(fromReply: reply.text) ?? [reply.text]
            let input = reply.usage?.promptTokenCount ?? 0
            let output = (reply.usage?.candidatesTokenCount ?? 0) + (reply.usage?.thoughtsTokenCount ?? 0)
            NSLog("PromptLab|%@|%d|%@|in=%d out=%d|%@", job.variant, job.index, job.tone.trainingName, input, output, options.joined(separator: " ¦ "))
            return (job.variant, input, output)
        } catch {
            NSLog("PromptLab|%@|%d|%@|error|%@", job.variant, job.index, job.tone.trainingName, error.localizedDescription)
            return nil
        }
    }

    private static func prompt(_ variant: String, tone: RewriteTone) -> String {
        // Add a variant here (and to `variants`) to compare a new prompt with the current one.
        return RewritePrompt.systemInstruction(tone: tone, language: .detect)
    }
}
#endif
