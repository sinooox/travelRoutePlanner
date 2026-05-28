import Foundation

enum JSONCoding {
    static let apiDecoder: JSONDecoder = {
        let d = JSONDecoder()
        return d
    }()

    static let apiEncoder: JSONEncoder = {
        let e = JSONEncoder()
        return e
    }()
}
