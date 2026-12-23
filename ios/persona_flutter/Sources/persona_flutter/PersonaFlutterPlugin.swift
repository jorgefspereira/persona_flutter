import Flutter
import UIKit
import Persona2

private let kTypeKey = "type";
private let kInquiryIdKey = "inquiryId";
private let kSessionTokenKey = "sessionToken";
private let kStatusKey = "status";
private let kFieldsKey = "fields";
private let kErrorKey = "error";
private let kCollectedDataKey = "collectedData";

@MainActor
public class PersonaFlutterPlugin: NSObject, FlutterPlugin, InquiryDelegate, InquiryCollectionDelegate, FlutterStreamHandler {
    var _eventSink: FlutterEventSink?
    var _inquiry: Inquiry?
    var _collectedData: InquiryData?
    var _disablePresentationAnimation: Bool = false
    
    
    public static func register(with registrar: FlutterPluginRegistrar) {
        let methodChannel = FlutterMethodChannel(name: "persona_flutter", binaryMessenger: registrar.messenger())
        let eventChannel = FlutterEventChannel(name: "persona_flutter/events", binaryMessenger: registrar.messenger())
        
        let instance = PersonaFlutterPlugin()
        registrar.addMethodCallDelegate(instance, channel: methodChannel)
        eventChannel.setStreamHandler(instance)
    }
    
    // MARK: Method Channel
    
    /// Description
    /// - Parameters:
    ///   - call: <#call description#>
    ///   - result: <#result description#>
    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "init":
            let arguments = call.arguments as! [String: Any]
            
            // Core identifiers
            let inquiryId = arguments["inquiryId"] as? String
            let templateId = arguments["templateId"] as? String
            let templateVersion = arguments["templateVersion"] as? String
            
            // Optional configuration
            let referenceId = arguments["referenceId"] as? String
            let accountId = arguments["accountId"] as? String
            let environmentId = arguments["environmentId"] as? String
            let environmentString = arguments["environment"] as? String
            let sessionToken = arguments["sessionToken"] as? String
            let themeSetId = arguments["themeSetId"] as? String
            let locale = arguments["locale"] as? String
            
            // Flags
            let returnCollectedData = arguments["returnCollectedData"] as? Bool ?? false
            _disablePresentationAnimation = arguments["disablePresentationAnimation"] as? Bool ?? false
            
            // Models
            var fields: [String: InquiryField]?
            var styleVariant: StyleVariant?
            
            /// Fields
            if let value = arguments["fields"] as? [String: Any] {
                fields = fieldsFromMap(value)
            }
            
            /// Style Variant
            if let variantString = arguments["styleVariant"] as? String {
                styleVariant = StyleVariant(rawValue: variantString)
            }
            
            var builder: InquiryTemplateBuilder?
            var inquiryBuilder: InquiryBuilder?
            
            // Initialize the appropriate builder
            if let inquiryId = inquiryId {
                inquiryBuilder = Inquiry.from(inquiryId: inquiryId, delegate: self)
            } else if let templateVersion = templateVersion {
                builder = Inquiry.from(templateVersion: templateVersion, delegate: self)
            } else if let templateId = templateId {
                builder = Inquiry.from(templateId: templateId, delegate: self)
            }
            
            // Apply common configurations to builder (template/version based)
            if var builder = builder { // Use var to allow modification
                if let referenceId = referenceId { builder = builder.referenceId(referenceId) }
                if let accountId = accountId { builder = builder.accountId(accountId) }
                if let environmentId = environmentId { builder = builder.environmentId(environmentId) }
                if let fields = fields { builder = builder.fields(fields) }
                if let themeSetId = themeSetId { builder = builder.themeSetId(themeSetId) }
                if let locale = locale { builder = builder.locale(locale) }
                if let styleVariant = styleVariant { builder = builder.styleVariant(styleVariant) }
                
                if let envString = environmentString,
                   let env = Environment(rawValue: envString) {
                    builder = builder.environment(env)
                }
                
                if returnCollectedData {
                    builder = builder.collectionDelegate(self)
                }
                
                // Add conditional adapters here if needed (NFC, SNA, WebRTC)
                
                _inquiry = builder.build()
            }
            
            // Apply common configurations to inquiryBuilder (inquiryId based)
            if var inquiryBuilder = inquiryBuilder { // Use var to allow modification
                if let sessionToken = sessionToken { inquiryBuilder = inquiryBuilder.sessionToken(sessionToken) }
                if let locale = locale { inquiryBuilder = inquiryBuilder.locale(locale) }
                if let styleVariant = styleVariant { inquiryBuilder = inquiryBuilder.styleVariant(styleVariant) }
                
                if returnCollectedData {
                    inquiryBuilder = inquiryBuilder.collectionDelegate(self)
                }
                
                // Add conditional adapters here if needed (NFC, SNA, WebRTC)
                
                _inquiry = inquiryBuilder.build()
            }
            
            // Reset collected data
            _collectedData = nil
            
            result(nil)
            
        case "start":
            guard let inquiry = _inquiry else {
                result(FlutterError(code: "not_initialized", message: "Inquiry not initialized", details: nil))
                return
            }
            guard let controller = Self.rootViewController else {
                result(FlutterError(code: "no_view_controller", message: "Could not find root view controller", details: nil))
                return
            }
            inquiry.start(from: controller, animated: !_disablePresentationAnimation)
            result(nil)
            
        case "dispose":
            if let inquiry = _inquiry {
                // Dismiss if currently presented
                if let controller = UIApplication.shared.delegate?.window??.rootViewController {
                    controller.dismiss(animated: true, completion: nil)
                }
                _inquiry = nil
            }
            result(nil)
            
        default:
            result(FlutterMethodNotImplemented)
        }
    }
    
    // MARK: Stream Handler
    
    public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        _eventSink = events;
        return nil
    }
    
    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        _eventSink = nil;
        return nil
    }
    
    // MARK: Inquiry Delegate
    
    public func inquiryComplete(inquiryId: String, status: String, fields: [String : InquiryField]) {
        guard let events = _eventSink else {
            return
        }
        
        let fieldsArray = mapFromFields(fields)
        
        var eventData: [String: Any] = [
            kTypeKey: "complete",
            kInquiryIdKey: inquiryId,
            kStatusKey: status,
            kFieldsKey: fieldsArray
        ]
        
        if let collectedData = _collectedData {
            eventData[kCollectedDataKey] = collectedData.toDictionary()
        }
        
        events(eventData)
    }
    
    public func inquiryCanceled(inquiryId: String?, sessionToken: String?) {
        guard let events = _eventSink else {
            return
        }
        
        events([kTypeKey: "canceled", kInquiryIdKey: inquiryId, kSessionTokenKey: sessionToken])
    }
    
    public func inquiryError(_ error: PersonaError) {
        guard let events = _eventSink else {
            return
        }
        
        events([kTypeKey: "error", kErrorKey: error.localizedDescription])
    }
    
    public func inquiryEventOccurred(event: InquiryEvent) {
        let canProcessEvent = switch event {
        case .start, .pageChange:
            true
        @unknown default:
            false
        }
        
        guard canProcessEvent, let events = _eventSink else { return }
        
        events([
            kTypeKey: "event",
            "event": inquiryEventToDictionary(event: event)
        ])
    }
    
    // MARK: InquiryCollectionDelegate

    public func collectionComplete(data: InquiryData) {
        _collectedData = data
    }
    
    // MARK: Convert Functions
    
    func inquiryEventToDictionary(event: InquiryEvent) -> [String: String] {
        switch event {
            case .start(let value):
                return [
                    "type": "start",
                    "inquiryId": value.inquiryId,
                    "sessionToken": value.sessionToken,
                ]
            case .pageChange(let value):
                return [
                    "type": "page_change",
                    "name": value.name,
                    "path": value.path,
                ]
            @unknown default:
                return [
                    "type": "unknown",
                    "value": "unknown"
                ]
        }
    }
    
    func mapFromFields(_ fields: [String: InquiryField]) -> [String: Any] {
        var result : [String : Any] = [:]
        
        for (key, field) in fields {
            
            switch field {
            case .bool(let value):
                result[key] = value
            case .string(let value):
                result[key] = value
            case .int(let value):
                result[key] = value
            case .float(let value):
                result[key] = value
            case .date(let value):
                if let aux = value {
                    result[key] = dateFormatter().string(from: aux)
                }
            case .datetime(let value):
                if let aux = value {
                    result[key] = dateFormatter().string(from: aux)
                }
            default:
                break
            }
        }
        
        return result
    }
    
    func fieldsFromMap(_ map: [String: Any]) -> [String: InquiryField] {
        var result : [String : InquiryField] = [:]
        
        for (key, value) in map {
            
            switch value {
            case is Bool:
                result[key] = InquiryField.bool(value as? Bool)
            case is String:
                result[key] = InquiryField.string(value as? String)
            case is Int:
                result[key] = InquiryField.int(value as? Int)
            case is Float:
                result[key] = InquiryField.float(value as? Float)
            case is Date:
                if let dateString = value as? String {
                    result[key] = InquiryField.date(dateFormatter().date(from: dateString))
                }
            default:
                break
            }
        }
        
        return result
    }
    
    // MARK: Helpers

    private static var rootViewController: UIViewController? {
        if let controller = UIApplication.shared.delegate?.window??.rootViewController {
            return controller
        }
        if #available(iOS 13.0, *) {
            return UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow }?
                .rootViewController
        }
        return nil
    }

    func dateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd hh:mm:ss"
        return formatter;
    }
}

@available(*, deprecated, renamed: "PersonaFlutterPlugin")
public typealias SwiftPersonaFlutterPlugin = PersonaFlutterPlugin

extension Environment {
    public static func from(rawValue: String?) -> Environment {
        // If nil, return default: production
        guard let rawValue = rawValue else {
            return .production
        }
        
        // If garbage passed in and can't be converted to Environment, then return default: production
        if let environment = Environment(rawValue: rawValue) {
            return environment
        } else {
            return .production
        }
    }
}

extension StyleVariant {
    public static func from(rawValue: String?) -> StyleVariant? {
        guard let rawValue = rawValue else {
            return nil
        }
        
        if let styleVariant = StyleVariant(rawValue: rawValue) {
            return styleVariant
        } else {
            return nil
        }
    }
}

extension InquiryData {
    func toDictionary() -> [String: Any?] {
        var inquiryData = [[String: Any?]]()
        for data in self.stepData {
            var currentStepData = [String: Any?]()

            switch data {
            case .ui(let uiData):
                currentStepData["type"] = "UiStepData"
                currentStepData["stepName"] = uiData.name
                currentStepData["componentParams"] = uiData.componentData.reduce(into: [[String: Any?]]()) { partial, element in
                    switch element {
                    case .int(let key, let value):
                        partial.append([key: value])
                    case .bool(let key, let value):
                        partial.append([key: value])
                    case .string(let key, let value):
                        partial.append([key: value])
                    case .strings(let key, let value):
                        partial.append([key: value])
                    case .double(let key, let value):
                        partial.append([key: value])
                    case .address(let key, let value):
                        partial.append([key: value])
                    default:
                        return
                    }
                }
            case .selfie(let selfieData):
                currentStepData["type"] = "SelfieStepData"
                currentStepData["stepName"] = selfieData.name
                if let centerPhoto = selfieData.centerPhoto {
                    currentStepData["centerCapture"] = [
                        "captureMethod": centerPhoto.captureMethod,
                        "absoluteFilePath": centerPhoto.filePath
                    ]
                }

                if let leftPhoto = selfieData.leftPhoto {
                    currentStepData["leftCapture"] = [
                        "captureMethod": leftPhoto.captureMethod,
                        "absoluteFilePath": leftPhoto.filePath
                    ]
                }

                if let rightPhoto = selfieData.rightPhoto {
                    currentStepData["rightCapture"] = [
                        "captureMethod": rightPhoto.captureMethod,
                        "absoluteFilePath": rightPhoto.filePath
                    ]
                }

            case .governmentId(let govIdData):
                currentStepData["type"] = "GovernmentIdStepData"
                currentStepData["stepName"] = govIdData.name

                var captures = [[String: Any]]()
                for file in govIdData.files {
                    captures.append([
                        "idClass": govIdData.idClass,
                        "captureMethod": file.captureMethod,
                        "side": file.page,
                        "frames": file.frames.map {
                            ["absoluteFilePath": $0.filePath]
                        }
                    ])
                }
                currentStepData["captures"] = captures
            case .document(let docData):
                currentStepData["type"] = "DocumentStepData"
                currentStepData["stepName"] = docData.name

                var documents = [[String: String]]()
                for file in docData.files {
                    documents.append(["absoluteFilePath": file.filePath])
                }
                currentStepData["documents"] = documents
            default:
                continue
            }
            inquiryData.append(currentStepData)
        }
        return ["stepData": inquiryData]
    }
}
