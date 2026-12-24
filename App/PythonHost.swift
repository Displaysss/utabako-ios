import Foundation
import Python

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
        return message
    }
}
