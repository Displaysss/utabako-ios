import Foundation

@MainActor
enum PythonHost {
    private static var result: String?

    static func start() -> String {
        if let result { return result }
        guard let resources = Bundle.main.resourcePath else { return "No app resources" }
        setenv("PYTHONHOME", resources + "/python", 1)
        setenv("PYTHONDONTWRITEBYTECODE", "1", 1)
        let output = URL.temporaryDirectory.appending(path: "python.txt")
        setenv("UTABAKO_OUTPUT", output.path, 1)
        setenv("PYTHONPATH", resources + "/app_packages", 1)
        Py_Initialize()
        let code = """
        import os, sys, ssl, sqlite3
        with open(os.environ["UTABAKO_OUTPUT"], "w") as file:
            file.write("Python " + sys.version.split()[0] + " works")
        """
        let status = PyRun_SimpleStringFlags(code, nil)
        let text = status == 0 ? (try? String(contentsOf: output, encoding: .utf8)) : nil
        let message = text ?? "Python started, but the test script failed"
        result = message
        _ = PyEval_SaveThread()
        return message
    }

    /// Call only after start(), and off the main thread.
    nonisolated static func download(_ address: String, to target: URL) -> String {
        let request = URL.temporaryDirectory.appending(path: "request.json")
        let reply = URL.temporaryDirectory.appending(path: "reply.txt")
        do {
            let body = ["url": address, "target": target.path]
            try JSONSerialization.data(withJSONObject: body).write(to: request)
            try? FileManager.default.removeItem(at: reply)
        } catch {
            return "Could not prepare the download: \(error.localizedDescription)"
        }
        let code = """
        import json, os, tempfile
        folder = tempfile.gettempdir()
        try:
            import certifi, yt_dlp
            os.environ["SSL_CERT_FILE"] = certifi.where()
            with open(os.path.join(os.environ["TMPDIR"], "request.json")) as file:
                job = json.load(file)
            errors = []
            warnings = []
            class Log:
                def debug(self, text):
                    if "Providers" in text or "[jsc" in text:
                        warnings.append(text[:200])
                def info(self, text): pass
                def warning(self, text): warnings.append(text[:200])
                def error(self, text): pass
            for client in ["default", "web", "tv", "web_safari"]:
                options = {"format": "bestaudio[ext=m4a]/18", "outtmpl": job["target"], "noplaylist": True,
                           "overwrites": True, "continuedl": False, "cachedir": False, "fixup": "never",
                           "verbose": True, "logger": Log(), "extractor_args": {"youtube": {"player_client": [client]}}}
                try:
                    with yt_dlp.YoutubeDL(options) as downloader:
                        info = downloader.extract_info(job["url"])
                    message = "Downloaded: " + info.get("title", "song") + " (" + client + ")"
                    break
                except Exception as error:
                    errors.append(client + ": " + str(error))
            else:
                message = "Failed: " + " | ".join(errors) + " | warnings: " + " / ".join(list(dict.fromkeys(warnings))[:6])
        except Exception as error:
            message = "Failed: " + str(error)
        with open(os.path.join(os.environ["TMPDIR"], "reply.txt"), "w") as file:
            file.write(message)
        """
        let state = PyGILState_Ensure()
        defer { PyGILState_Release(state) }
        _ = PyRun_SimpleStringFlags(code, nil)
        return (try? String(contentsOf: reply, encoding: .utf8)) ?? "Failed: Python gave no reply"
    }
}
