import Fluent
import Vapor

final class POICategory: Model, @unchecked Sendable {
    static let schema = "poi_categories"

    @ID(custom: "id", generatedBy: .database)
    var id: Int64?

    @Field(key: "code")
    var code: String

    @Field(key: "name")
    var name: String

    init() {}

    init(id: Int64? = nil, code: String, name: String) {
        self.id = id
        self.code = code
        self.name = name
    }
}
