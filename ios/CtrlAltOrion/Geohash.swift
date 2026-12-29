import Foundation

enum Geohash {
    static let alphabet = Array("0123456789bcdefghjkmnpqrstuvwxyz")

    /// 12-character geohash, the precision Grindr's location call takes.
    static func encode(lat: Double, lng: Double, length: Int = 12) -> String {
        var latRange = (-90.0, 90.0)
        var lngRange = (-180.0, 180.0)
        let bits = [16, 8, 4, 2, 1]
        var even = true
        var bit = 0
        var chunk = 0
        var out = ""
        while out.count < length {
            if even {
                let mid = (lngRange.0 + lngRange.1) / 2
                if lng >= mid { chunk |= bits[bit]; lngRange.0 = mid } else { lngRange.1 = mid }
            } else {
                let mid = (latRange.0 + latRange.1) / 2
                if lat >= mid { chunk |= bits[bit]; latRange.0 = mid } else { latRange.1 = mid }
            }
            even.toggle()
            if bit < 4 {
                bit += 1
            } else {
                out.append(alphabet[chunk])
                bit = 0
                chunk = 0
            }
        }
        return out
    }

    static func isValid(_ value: String?) -> Bool {
        guard let value, value.count == 12 else { return false }
        return value.allSatisfy { alphabet.contains($0) }
    }

    /// The centre point of a geohash.
    static func decode(_ value: String) -> (lat: Double, lng: Double)? {
        guard !value.isEmpty else { return nil }
        var latRange = (-90.0, 90.0)
        var lngRange = (-180.0, 180.0)
        let bits = [16, 8, 4, 2, 1]
        var even = true
        for char in value {
            guard let index = alphabet.firstIndex(of: char) else { return nil }
            for mask in bits {
                if even {
                    let mid = (lngRange.0 + lngRange.1) / 2
                    if index & mask != 0 { lngRange.0 = mid } else { lngRange.1 = mid }
                } else {
                    let mid = (latRange.0 + latRange.1) / 2
                    if index & mask != 0 { latRange.0 = mid } else { latRange.1 = mid }
                }
                even.toggle()
            }
        }
        return ((latRange.0 + latRange.1) / 2, (lngRange.0 + lngRange.1) / 2)
    }

    /// Grindr locks an account when its location is set inside the UK.
    static func inUK(lat: Double, lng: Double) -> Bool {
        (49.5...61.0).contains(lat) && (-8.5...2.0).contains(lng)
    }
}
