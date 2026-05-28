import Fluent
import Vapor

final class POICategoryLink: Model, @unchecked Sendable {
    static let schema = "poi_category_links"

    final class IDValue: Fields, Hashable, @unchecked Sendable {
        @Parent(key: "poi_id")
        var poi: POI

        @Parent(key: "category_id")
        var category: POICategory

        init() {}

        init(poiID: POI.IDValue, categoryID: POICategory.IDValue) {
            self.$poi.id = poiID
            self.$category.id = categoryID
        }

        static func == (lhs: IDValue, rhs: IDValue) -> Bool {
            lhs.$poi.id == rhs.$poi.id && lhs.$category.id == rhs.$category.id
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(self.$poi.id)
            hasher.combine(self.$category.id)
        }
    }

    @CompositeID
    var id: IDValue?

    init() {}

    init(poiID: POI.IDValue, categoryID: POICategory.IDValue) {
        self.id = .init(poiID: poiID, categoryID: categoryID)
    }
}
