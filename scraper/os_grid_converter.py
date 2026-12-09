import re
from bng_latlon import OSGB36toWGS84

# Ordnance Survey 100km grid square offsets (in meters from false origin SV)
GRID_LETTERS = {
    'SV': (0, 0), 'SW': (1, 0), 'SX': (2, 0), 'SY': (3, 0), 'SZ': (4, 0), 'TV': (5, 0),
    'SR': (1, 1), 'SS': (2, 1), 'ST': (3, 1), 'SU': (4, 1), 'TQ': (5, 1), 'TR': (6, 1),
    'SM': (1, 2), 'SN': (2, 2), 'SO': (3, 2), 'SP': (4, 2), 'TL': (5, 2), 'TM': (6, 2),
    'SH': (2, 3), 'SJ': (3, 3), 'SK': (4, 3), 'TF': (5, 3), 'TG': (6, 3),
    'SC': (2, 4), 'SD': (3, 4), 'SE': (4, 4), 'TA': (5, 4),
    'NW': (1, 5), 'NX': (2, 5), 'NY': (3, 5), 'NZ': (4, 5), 'OV': (5, 5),
    'NR': (1, 6), 'NS': (2, 6), 'NT': (3, 6), 'NU': (4, 6),
    'NL': (0, 7), 'NM': (1, 7), 'NN': (2, 7), 'NO': (3, 7),
    'NF': (0, 8), 'NG': (1, 8), 'NH': (2, 8), 'NJ': (3, 8), 'NK': (4, 8),
    'NA': (0, 9), 'NB': (1, 9), 'NC': (2, 9), 'ND': (3, 9),
    'HW': (1, 10), 'HX': (2, 10), 'HY': (3, 10), 'HZ': (4, 10),
    'HT': (3, 11), 'HU': (4, 11), 'HP': (4, 12),
}


def grid_ref_to_lat_lon(grid_ref: str) -> tuple[float, float] | None:
    """Converts a UK OS Grid Reference (e.g., 'NY 215 074') to (lat, lon)."""
    cleaned = re.sub(r'\s+', '', grid_ref.upper())
    match = re.match(r'^([A-Z]{2})(\d+)$', cleaned)
    if not match:
        return None

    letters, digits = match.groups()
    if letters not in GRID_LETTERS or len(digits) % 2 != 0:
        return None

    half = len(digits) // 2
    easting_str = digits[:half].ljust(5, '0')
    northing_str = digits[half:].ljust(5, '0')

    grid_x, grid_y = GRID_LETTERS[letters]
    easting = grid_x * 100000 + int(easting_str)
    northing = grid_y * 100000 + int(northing_str)

    lat, lon = OSGB36toWGS84(easting, northing)
    return round(lat, 6), round(lon, 6)


if __name__ == '__main__':
    # Quick local test with Wasdale Head (NY 187 087) and The Cheviot (NT 954 198)
    print("Wasdale Head:", grid_ref_to_lat_lon("NY 187 087"))
    print("Cheviot Goat:", grid_ref_to_lat_lon("NT 954 198"))
