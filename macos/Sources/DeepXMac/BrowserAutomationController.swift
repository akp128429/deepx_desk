import AppKit
import Foundation

final class BrowserAutomationController {
    enum Browser: String { case safari = "Safari", chrome = "Google Chrome" }

    func openURL(_ raw: String) throws {
        guard let components = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = components.scheme?.lowercased(),
              ["https", "http"].contains(scheme),
              let host = components.host, !host.isEmpty,
              let url = components.url else {
            throw failure("Only complete http:// or https:// URLs are allowed.")
        }
        guard NSWorkspace.shared.open(url) else { throw failure("macOS could not open the URL in the default browser.") }
    }

    func inspectFrontBrowser() -> String {
        do {
            let raw = try execute("JSON.stringify({title:document.title,url:location.href})", in: selectedBrowser(), tabIndex: nil)
            guard let data = raw.data(using: .utf8), let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "Browser returned no tab metadata." }
            return "\(object["title"] as? String ?? "Untitled")\n\(object["url"] as? String ?? "")"
        } catch { return "Browser inspection failed: " + error.localizedDescription }
    }
    func extractActivePageText() -> String {
        do {
            let b = try selectedBrowser()
            let js = "JSON.stringify({title:document.title,url:location.href,text:(document.body?.innerText||'').slice(0,12000)})"
            return try execute(js, in: b, tabIndex: nil)
        } catch { return "Browser page extraction failed: " + error.localizedDescription }
    }

    func listTabs() -> String {
        do {
            let b = try selectedBrowser()
            let script: String
            if b == .safari {
                script = """
                tell application "Safari"
                    if (count of windows) is 0 then return "No Safari windows."
                    set output to ""
                    repeat with wi from 1 to count of windows
                        repeat with ti from 1 to count of tabs of window wi
                            set t to tab ti of window wi
                            set output to output & "window=" & wi & " tab=" & ti & " | " & (name of t) & " | " & (URL of t) & linefeed
                        end repeat
                    end repeat
                    return output
                end tell
                """
            } else {
                script = """
                tell application "Google Chrome"
                    if (count of windows) is 0 then return "No Chrome windows."
                    set output to ""
                    repeat with wi from 1 to count of windows
                        repeat with ti from 1 to count of tabs of window wi
                            set t to tab ti of window wi
                            set output to output & "window=" & wi & " tab=" & ti & " | " & (title of t) & " | " & (URL of t) & linefeed
                        end repeat
                    end repeat
                    return output
                end tell
                """
            }
            return try runAppleScript(script)
        } catch { return "Could not list browser tabs: " + error.localizedDescription }
    }

    func selectTab(windowIndex: Int, tabIndex: Int) throws -> String {
        guard (1...50).contains(windowIndex), (1...100).contains(tabIndex) else { throw failure("Window/tab index is outside the supported range.") }
        let b = try selectedBrowser()
        let script = b == .safari
            ? "tell application \"Safari\"\nif (count of windows) < \(windowIndex) then error \"Window not found.\"\nif (count of tabs of window \(windowIndex)) < \(tabIndex) then error \"Tab not found.\"\nset current tab of window \(windowIndex) to tab \(tabIndex) of window \(windowIndex)\nset index of window \(windowIndex) to 1\nactivate\nreturn \"Selected Safari window \(windowIndex), tab \(tabIndex).\"\nend tell"
            : "tell application \"Google Chrome\"\nif (count of windows) < \(windowIndex) then error \"Window not found.\"\nif (count of tabs of window \(windowIndex)) < \(tabIndex) then error \"Tab not found.\"\nset active tab index of window \(windowIndex) to \(tabIndex)\nset index of window \(windowIndex) to 1\nactivate\nreturn \"Selected Chrome window \(windowIndex), tab \(tabIndex).\"\nend tell"
        return try runAppleScript(script)
    }

    func inspectForms(tabIndex: Int? = nil) throws -> String {
        let js = """
        JSON.stringify(Array.from(document.forms).slice(0,40).map((f,i)=>({
          index:i, id:f.id, name:f.name, action:f.action, method:(f.method||'get').toUpperCase(),
          controls:Array.from(f.elements).slice(0,100).map((e)=>({
            tag:e.tagName.toLowerCase(),type:(e.type||'').toLowerCase(),name:e.name||'',id:e.id||'',
            label:(e.labels&&e.labels.length?e.labels[0].innerText:'')||e.getAttribute('aria-label')||e.placeholder||'',
            required:!!e.required,disabled:!!e.disabled, value:(['password','file','hidden'].includes((e.type||'').toLowerCase())?'[not exposed]':(e.value||'')).slice(0,200),
            options:e.tagName==='SELECT'?Array.from(e.options).slice(0,50).map(o=>({label:o.text,value:o.value})):undefined
          }))
        }))))
        """
        return try execute(js, in: selectedBrowser(), tabIndex: tabIndex)
    }

    func fillForm(fields: [String: String], tabIndex: Int? = nil) throws -> String {
        guard !fields.isEmpty, fields.count <= 50,
              fields.allSatisfy({ !$0.key.isEmpty && $0.key.count <= 300 && $0.value.count <= 2000 }) else {
            throw failure("Provide 1–50 CSS-selector/value pairs; each value is limited to 2,000 characters.")
        }
        let data = try JSONSerialization.data(withJSONObject: fields, options: [.fragmentsAllowed])
        let json = String(data: data, encoding: .utf8) ?? "{}"
        let js = """
        (()=>{const fields=\(json);const out=[];for(const [selector,value] of Object.entries(fields)){
          let el;try{el=document.querySelector(selector)}catch(e){out.push({selector,ok:false,error:'Invalid CSS selector'});continue}
          if(!el){out.push({selector,ok:false,error:'Element not found'});continue}
          const type=(el.type||'').toLowerCase();
          if(el.disabled||el.readOnly||['password','file','hidden','submit','button','reset'].includes(type)){out.push({selector,ok:false,error:'Field is disabled, read-only or restricted'});continue}
          if(!(['INPUT','TEXTAREA','SELECT'].includes(el.tagName)||el.isContentEditable)){out.push({selector,ok:false,error:'Target is not an editable form control'});continue}
          if(['checkbox','radio'].includes(type)){el.checked=['true','1','yes','checked'].includes(String(value).toLowerCase())}
          else if(el.tagName==='SELECT'){const option=Array.from(el.options).find(o=>o.value===value||o.text===value);if(!option){out.push({selector,ok:false,error:'No matching select option'});continue}el.value=option.value}
          else if(el.isContentEditable){el.textContent=value}
          else {const setter=Object.getOwnPropertyDescriptor(el.tagName==='TEXTAREA'?HTMLTextAreaElement.prototype:HTMLInputElement.prototype,'value')?.set;if(setter)setter.call(el,value);else el.value=value}
          el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}));out.push({selector,ok:true})
        }return JSON.stringify({filled:out.filter(x=>x.ok).length,results:out})})()
        """
        return try execute(js, in: selectedBrowser(), tabIndex: tabIndex)
    }

    func submitForm(selector: String, tabIndex: Int? = nil) throws -> String {
        guard !selector.isEmpty, selector.count <= 300 else { throw failure("A form CSS selector (max 300 characters) is required.") }
        let data = try JSONSerialization.data(withJSONObject: selector, options: [.fragmentsAllowed])
        let literal = String(data: data, encoding: .utf8) ?? "\"form\""
        let js = """
        (()=>{let f;try{f=document.querySelector(\(literal))}catch(e){return 'ERROR: Invalid CSS selector'}if(!f||f.tagName!=='FORM')return 'ERROR: Form not found';if(!f.checkValidity()){f.reportValidity();return 'ERROR: Form validation failed; required fields or constraints need attention.'}f.requestSubmit();return 'Form submit requested. Check the resulting page and any confirmation.'})()
        """
        return try execute(js, in: selectedBrowser(), tabIndex: tabIndex)
    }

    private func selectedBrowser() throws -> Browser {
        let script = """
        tell application "System Events"
            set runningNames to name of every application process whose background only is false
            set frontName to name of first application process whose frontmost is true
        end tell
        if frontName is "Safari" then return "Safari"
        if frontName is "Google Chrome" then return "Google Chrome"
        if runningNames contains "Safari" then return "Safari"
        if runningNames contains "Google Chrome" then return "Google Chrome"
        return "NONE"
        """
        let name = try runAppleScript(script)
        guard let browser = Browser(rawValue: name.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw failure("Open Safari or Google Chrome first. Browser automation does not control other browsers.")
        }
        return browser
    }

    private func execute(_ javascript: String, in browser: Browser, tabIndex: Int?) throws -> String {
        let escaped = javascript.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n")
        let script: String
        if browser == .safari {
            let target = tabIndex.map { "tab \($0) of front window" } ?? "current tab of front window"
            script = "tell application \"Safari\"\nif (count of windows) is 0 then error \"No Safari window.\"\ndo JavaScript \"\(escaped)\" in \(target)\nend tell"
        } else {
            let target = tabIndex.map { "tab \($0) of front window" } ?? "active tab of front window"
            script = "tell application \"Google Chrome\"\nif (count of windows) is 0 then error \"No Chrome window.\"\nexecute \(target) javascript \"\(escaped)\"\nend tell"
        }
        return try runAppleScript(script)
    }

    private func runAppleScript(_ source: String) throws -> String {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error { throw failure(error[NSAppleScript.errorMessage] as? String ?? "AppleScript automation failed. Check macOS Automation permissions.") }
        return result?.stringValue ?? ""
    }

    private func failure(_ message: String) -> NSError {
        NSError(domain: "DeepXBrowser", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
