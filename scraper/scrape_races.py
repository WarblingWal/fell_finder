import hashlib
import json
import os
import re
import socket
from datetime import datetime, timezone
from typing import Set

import firebase_admin
import requests
import urllib3.util.connection as urllib3_cn
from bs4 import BeautifulSoup
from firebase_admin import credentials, firestore
from os_grid_converter import grid_ref_to_lat_lon as grid_ref_to_latlon


def _allowed_gai_family():
    return socket.AF_INET


urllib3_cn.allowed_gai_family = _allowed_gai_family

# 1. Initialize Firebase Admin SDK (supports local serviceAccountKey.json & GitHub Actions secret)
KEY_PATH = os.path.join(os.path.dirname(__file__), 'serviceAccountKey.json')
if os.path.exists(KEY_PATH):
    cred = credentials.Certificate(KEY_PATH)
    firebase_admin.initialize_app(cred)
elif os.environ.get('FIREBASE_SERVICE_ACCOUNT'):
    cred_dict = json.loads(os.environ['FIREBASE_SERVICE_ACCOUNT'])
    cred = credentials.Certificate(cred_dict)
    firebase_admin.initialize_app(cred)
else:
    firebase_admin.initialize_app()

db = firestore.client()

HEADERS = {
    'User-Agent': 'FellFinderUK-Bot/1.0 (+https://fellfinder.co.uk)'
}


def get_deleted_race_ids() -> Set[str]:
    """Fetches race IDs deleted by admins so scrapers never re-add them."""
    return {doc.id for doc in db.collection('deleted_races').stream()}


def make_race_id(prefix: str, title: str, date_str: str) -> str:
    slug = re.sub(r'[^a-z0-9]+', '-', title.lower()).strip('-')
    short_hash = hashlib.sha1(f'{prefix}-{slug}-{date_str}'.encode()).hexdigest()[:6]
    return f'{prefix}-{slug}-{short_hash}'


def upsert_live_race(race_data: dict, deleted_ids: Set[str]):
    """Skips deleted IDs and organiser-edited races, converts OS Grid Ref if needed, and upserts into Firestore."""
    race_id = race_data['id']
    if race_id in deleted_ids:
        print(f"Skipping {race_data['name']} ({race_id}): in deleted_races blocklist")
        return

    doc_ref = db.collection('races').document(race_id)
    existing_doc = doc_ref.get()
    if existing_doc.exists and existing_doc.to_dict().get('editedByOrganiser') is True:
        print(f"Skipping {race_data['name']} ({race_id}): locked by organiser edits")
        return

    if 'latitude' not in race_data or 'longitude' not in race_data:
        coords = grid_ref_to_latlon(race_data.get('osGridRef', ''))
        if not coords:
            print(f"Skipping {race_data['name']}: invalid OS Grid Ref")
            return
        race_data['latitude'], race_data['longitude'] = coords

    doc_ref.set(race_data, merge=True)
    print(f"Synced live race: {race_data['name']} ({race_data.get('osGridRef') or 'coords'})")



def scrape_ne_championships(deleted_ids: Set[str]):
    """Parses live counter races from northeastfellrunningchampionships.uk."""
    url = 'https://northeastfellrunningchampionships.uk'
    try:
        resp = requests.get(url, headers=HEADERS, timeout=20)
        resp.raise_for_status()
        soup = BeautifulSoup(resp.text, 'html.parser')

        year_match = re.search(r'\b(202[6-9])\s+Races\b', soup.get_text(' '))
        race_year = int(year_match.group(1)) if year_match else 2027

        pattern = re.compile(
            r'(?:Race\s*\d+:\s*)?([A-Za-z0-9\s\'’-]+?)\s*[–-]\s*'
            r'(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\s+'
            r'(\d{1,2}\s+[A-Za-z]+)\s*[–-]\s*(.+)',
            re.IGNORECASE,
        )

        count = 0
        for tag in soup.find_all(['p', 'li', 'h3', 'h4']):
            text = ' '.join(tag.get_text(' ', strip=True).split())
            match = pattern.search(text)
            if not match:
                continue

            title = match.group(1).strip()
            day_month = match.group(2).strip()
            location = match.group(3).strip(' ,–-')

            try:
                dt = datetime.strptime(f'{day_month} {race_year}', '%d %B %Y').replace(
                    hour=11, minute=0
                )
            except ValueError:
                continue

            county = 'Northumberland'
            lat, lon = 55.25, -2.05
            loc_lower = location.lower()
            if any(k in loc_lower for k in ('weardale', 'teesdale', 'durham', 'holwick')):
                county = 'County Durham'
                lat, lon = 54.68, -2.08
            elif any(k in loc_lower for k in ('north york', 'chop gate', 'gisborough', 'bilsdale')):
                county = 'North Yorkshire'
                lat, lon = 54.45, -1.15

            race_id = make_race_id(f'ne{str(race_year)[-2:]}', title, dt.strftime('%Y-%m-%d'))
            upsert_live_race({
                'id': race_id,
                'name': title,
                'date': dt.isoformat(),
                'county': county,
                'fraCategory': 'BM',
                'distanceKm': 14.0,
                'climbMeters': 550,
                'osGridRef': '',
                'latitude': lat,
                'longitude': lon,
                'entryOnDay': True,
                'entryMethod': 'Pre-entry / EOD',
                'organisingClub': 'NECAA / NEHRA',
                'routeMapUrl': url,
                'entryUrl': url,
                'championship': 'North East Champs',
            }, deleted_ids)
            count += 1

        print(f"Processed {count} North East Championships fixtures.")
    except Exception as exc:
        print(f"NE Championships scrape notice (non-fatal): {exc}")


def scrape_esk_valley(deleted_ids: Set[str]):
    """Parses live race tables from eskvalleyfellclub.org."""
    url = 'https://eskvalleyfellclub.org' + '/wp/esk-valley-fell-club/races/'
    try:
        resp = requests.get(url, headers=HEADERS, timeout=20)
        resp.raise_for_status()
        soup = BeautifulSoup(resp.text, 'html.parser')

        count = 0
        for table in soup.select('table'):
            heading = table.find_previous(['h1', 'h2', 'h3', 'h4', 'p'])
            heading_text = heading.get_text(' ', strip=True) if heading else ''
            yr_match = re.search(r'\b(202[6-9])\b', heading_text)
            table_year = int(yr_match.group(1)) if yr_match else 2027

            for row in table.select('tr'):
                cols = [c.get_text(' ', strip=True) for c in row.find_all(['td', 'th'])]
                if len(cols) < 4:
                    continue

                raw_date = cols[0].strip()
                dt = None
                for fmt in ('%d-%b %Y', '%d-%B %Y', '%d %b %Y', '%d %B %Y', '%d/%m/%Y'):
                    try:
                        dt = datetime.strptime(f'{raw_date} {table_year}', fmt).replace(hour=10, minute=30)
                        break
                    except ValueError:
                        continue

                if not dt:
                    continue

                time_match = re.search(r'(\d{1,2})[.:](\d{2})', cols[2])
                if time_match:
                    dt = dt.replace(hour=int(time_match.group(1)), minute=int(time_match.group(2)))

                title = cols[3].strip()
                if len(title) < 3 or title.lower() in ('race', 'event'):
                    continue

                row_text = ' '.join(cols)
                organiser = cols[4].strip() if len(cols) > 4 and cols[4].strip() else 'Esk Valley Fell Club'
                entry_info = cols[6].strip() if len(cols) > 6 else ''
                is_eod = 'entry on day' in entry_info.lower() or 'eod' in entry_info.lower()

                link_tag = row.find('a', href=True)
                entry_url = link_tag['href'] if link_tag else url

                cat_match = re.search(r'\b([ABC][SML])\b', row_text)
                fra_cat = cat_match.group(1) if cat_match else 'BM'

                dist_match = re.search(r'(\d+(?:\.\d+)?)\s*km', row_text, re.IGNORECASE)
                climb_match = re.search(r'/\s*(\d{2,4})\s*m\b', row_text, re.IGNORECASE)
                if not dist_match or not climb_match:
                    continue
                distance_km = float(dist_match.group(1))
                climb_meters = int(climb_match.group(1))

                grid_match = re.search(r'\b([A-Z]{2}\s*\d{3}\s*\d{3})\b', row_text)
                grid_ref = grid_match.group(1) if grid_match else ''
                coords = grid_ref_to_latlon(grid_ref) if grid_ref else None
                if not coords:
                    continue

                race_id = make_race_id('evfc', title, dt.strftime('%Y-%m-%d'))
                upsert_live_race({
                    'id': race_id,
                    'name': title,
                    'date': dt.isoformat(),
                    'county': 'North Yorkshire',
                    'fraCategory': fra_cat,
                    'distanceKm': distance_km,
                    'climbMeters': climb_meters,
                    'osGridRef': grid_ref,
                    'latitude': coords[0],
                    'longitude': coords[1],
                    'entryOnDay': is_eod,
                    'entryMethod': entry_info if entry_info else ('Entry on the Day' if is_eod else 'Pre-entry Online'),
                    'organisingClub': organiser,
                    'routeMapUrl': url,
                    'entryUrl': entry_url,
                    'championship': 'Esk Valley Series',
                }, deleted_ids)
                count += 1

        print(f"Processed {count} Esk Valley Fell Club fixtures.")
    except Exception as exc:
        print(f"Esk Valley scrape notice (non-fatal): {exc}")




def scrape_sientries_to_staging():
    """Scrapes SiEntries public event listings and stages new candidates in 'pending_review'."""
    url = 'https://sientries.co.uk'
    try:
        resp = requests.get(url, headers=HEADERS, timeout=15)
        resp.raise_for_status()
        soup = BeautifulSoup(resp.text, 'html.parser')

        staged_count = 0
        for link in soup.find_all('a', href=re.compile(r'event\.php\?event_id=\d+')):
            title = link.get_text(strip=True)
            href = link['href']
            if not title or len(title) < 4:
                continue

            event_id_match = re.search(r'event_id=(\d+)', href)
            if not event_id_match:
                continue

            doc_id = f"sientries_{event_id_match.group(1)}"
            full_url = href if href.startswith('http') else f"https://sientries.co.uk{href.lstrip('/')}"
            db.collection('pending_review').document(doc_id).set({
                'source': 'SiEntries',
                'rawTitle': title,
                'entryUrl': full_url,
                'status': 'pending',
                'scrapedAt': datetime.now(timezone.utc).isoformat(),
            }, merge=True)
            staged_count += 1

        print(f"Staged {staged_count} SiEntries candidates into 'pending_review'.")
    except Exception as exc:
        print(f"SiEntries scrape notice (non-fatal): {exc}")


def scrape_lakeland_classics(deleted_ids: Set[str]):
    """Parses live counter races from lakelandclassicstrophy.org.uk."""
    url = 'https://lakelandclassicstrophy.org.uk'
    known_lakes_coords = {
        'duddon': ('SD 219 959', 29.0, 1830, 'AL'),
        'ennerdale': ('NY 108 153', 37.0, 2290, 'AL'),
        'buttermere': ('NY 174 169', 34.0, 2400, 'AL'),
        'wasdale': ('NY 187 087', 34.0, 2750, 'AL'),
        'borrowdale': ('NY 256 141', 27.0, 2000, 'AL'),
        'langdale': ('NY 295 064', 22.5, 1220, 'AL'),
        'three shires': ('NY 305 033', 21.0, 1220, 'AL'),
    }
    try:
        resp = requests.get(url, headers=HEADERS, timeout=20)
        resp.raise_for_status()
        soup = BeautifulSoup(resp.text, 'html.parser')

        text = ' '.join(soup.get_text(' ', strip=True).split())
        pattern = re.compile(
            r'(?:Super\s+Long|Long)\s+([ABC])\s+'
            r'(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)\s+'
            r'(\d{2}-\d{2}-\d{2})\s+'
            r'([A-Za-z0-9\s\'’-]+?)\s+more details',
            re.IGNORECASE,
        )

        count = 0
        for match in pattern.finditer(text):
            cat_letter = match.group(1).upper()
            date_str = match.group(2).strip()
            title = match.group(3).strip()

            try:
                dt = datetime.strptime(date_str, '%d-%m-%y').replace(hour=11, minute=0)
            except ValueError:
                continue

            grid_ref, dist_km, climb_m, fra_cat = 'NY 256 141', 28.0, 2000, f'{cat_letter}L'
            title_lower = title.lower()
            for key, meta in known_lakes_coords.items():
                if key in title_lower:
                    grid_ref, dist_km, climb_m, fra_cat = meta
                    break

            coords = grid_ref_to_latlon(grid_ref) or (54.4678, -3.2571)
            race_id = make_race_id('lct', title, dt.strftime('%Y-%m-%d'))
            upsert_live_race({
                'id': race_id,
                'name': title,
                'date': dt.isoformat(),
                'county': 'Cumbria',
                'fraCategory': fra_cat,
                'distanceKm': dist_km,
                'climbMeters': climb_m,
                'osGridRef': grid_ref,
                'latitude': coords[0],
                'longitude': coords[1],
                'entryOnDay': False,
                'entryMethod': 'Pre-entry Online',
                'organisingClub': 'Lakeland Classics Trophy',
                'routeMapUrl': url,
                'entryUrl': url,
                'championship': 'Lakeland Classics',
            }, deleted_ids)
            count += 1

        print(f"Processed {count} Lakeland Classics Trophy fixtures.")
    except Exception as exc:
        print(f"Lakeland Classics scrape notice (non-fatal): {exc}")


def scrape_fra_races(deleted_ids: Set[str]):
    """Parses live upcoming races and championship counters from fellrunner.org.uk."""
    base = 'https://fellrunner.org.uk'
    endpoints = [
        (base + '/races/england/2027', None),
        (base + '/races/england/lake-district', None),
        (base + '/races/england/northumberland-durham', 'North East Champs'),
        (base + '/championships/english-championships', 'FRA English'),
        (base + '/championships/british-championships', 'FRA British'),
    ]
    region_defaults = {
        'northumberland': ('Northumberland', (55.31, -2.05)),
        'durham': ('County Durham', (54.72, -2.08)),
        'north york moors': ('North Yorkshire', (54.45, -1.05)),
        'york. dales': ('Yorkshire Dales', (54.18, -2.15)),
        'yorkshire dales': ('Yorkshire Dales', (54.18, -2.15)),
        'lake district': ('Cumbria', (54.46, -3.09)),
        'cumbria': ('Cumbria', (54.46, -3.09)),
        'north pennines': ('North Pennines', (54.68, -2.42)),
        'peak district': ('Peak District', (53.35, -1.80)),
        'south/west pennines': ('South & West Pennines', (53.75, -2.05)),
        'shropshire': ('Shropshire', (52.55, -2.82)),
        'cheviot': ('Northumberland', (55.47, -2.07)),
    }
    total_count = 0

    for url, champ_tag in endpoints:
        try:
            resp = requests.get(url, headers=HEADERS, timeout=20)
            resp.raise_for_status()
            soup = BeautifulSoup(resp.text, 'html.parser')

            for row in soup.select('table tr'):
                cols = [c.get_text(' ', strip=True) for c in row.find_all(['td', 'th'])]
                if len(cols) < 2:
                    continue

                row_text = ' '.join(cols)
                date_match = re.search(
                    r'\b(\d{1,2}\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{2,4})\b',
                    row_text,
                    re.IGNORECASE,
                )
                if not date_match:
                    continue

                raw_date = date_match.group(1)
                dt = None
                for fmt in ('%d %b %Y', '%d %B %Y', '%d %b %y', '%d %B %y'):
                    try:
                        dt = datetime.strptime(raw_date, fmt).replace(hour=11, minute=0)
                        break
                    except ValueError:
                        continue
                if not dt:
                    continue

                link_tag = row.find('a', href=True)
                title = link_tag.get_text(' ', strip=True) if link_tag else cols[1].strip()
                if not title or len(title) < 3:
                    continue

                entry_url = link_tag['href'] if link_tag else url
                if not entry_url.startswith('http'):
                    entry_url = f"{base}/{entry_url.lstrip('/')}"

                cat_match = re.search(r'\b([ABC][SML]|CS|CM|CL|O|Relay)\b', row_text)
                fra_cat = cat_match.group(1) if cat_match else 'BM'

                county = (
                    'Cumbria'
                    if (champ_tag in ('FRA English', 'FRA British') or url.endswith('/lake-district'))
                    else 'UK'
                )
                coords = (54.4609, -3.0886)
                row_lower = row_text.lower()
                for reg_key, (reg_county, reg_coords) in region_defaults.items():
                    if reg_key in row_lower:
                        county = reg_county
                        coords = reg_coords
                        break

                distance_km = None
                climb_meters = None
                grid_ref = ''
                entry_on_day = 'eod' in row_lower
                verified_coords = False

                # Fetch individual race detail page for exact OS Grid Ref, distance & climb
                if '/races/' in entry_url and entry_url != url:
                    try:
                        detail_resp = requests.get(entry_url, headers=HEADERS, timeout=10)
                        if detail_resp.ok:
                            detail_text = ' '.join(
                                BeautifulSoup(detail_resp.text, 'html.parser').get_text(' ', strip=True).split()
                            )
                            g_match = re.search(r'\b([A-Z]{2}\s*\d{3}\s*\d{3})\b', detail_text)
                            if g_match:
                                grid_ref = g_match.group(1)
                                parsed_coords = grid_ref_to_latlon(grid_ref)
                                if parsed_coords:
                                    coords = parsed_coords
                                    verified_coords = True
                            d_match = re.search(r'(\d+(?:\.\d+)?)\s*km', detail_text, re.IGNORECASE)
                            c_match = re.search(r'Climb\s*(\d{2,4})\s*m', detail_text, re.IGNORECASE)
                            if d_match:
                                distance_km = float(d_match.group(1))
                            if c_match:
                                climb_meters = int(c_match.group(1))
                            if 'entry on day' in detail_text.lower() and 'no entry on day' not in detail_text.lower():
                                entry_on_day = True
                    except Exception:
                        pass

                # Require verified distance/climb/grid ref unless it is an official championship counter
                if not verified_coords or distance_km is None or climb_meters is None:
                    if not champ_tag:
                        continue
                    distance_km = distance_km or 14.0
                    climb_meters = climb_meters or 500

                race_id = make_race_id('fra', title, dt.strftime('%Y-%m-%d'))
                upsert_live_race({
                    'id': race_id,
                    'name': title,
                    'date': dt.isoformat(),
                    'county': county,
                    'fraCategory': fra_cat,
                    'distanceKm': distance_km,
                    'climbMeters': climb_meters,
                    'osGridRef': grid_ref,
                    'latitude': coords[0],
                    'longitude': coords[1],
                    'entryOnDay': entry_on_day,
                    'entryMethod': 'Entry on the Day' if entry_on_day else 'Pre-entry / FRA',
                    'organisingClub': 'FRA Affiliated Club',
                    'routeMapUrl': entry_url,
                    'entryUrl': entry_url,
                    'championship': champ_tag,
                }, deleted_ids)
                total_count += 1
        except Exception as exc:
            print(f"FRA scrape notice for {url} (non-fatal): {exc}")

    print(f"Processed {total_count} FRA fixtures.")




if __name__ == '__main__':
    print("--- Running FellFinder UK Race Ingestion Pipeline ---")
    deleted_ids = get_deleted_race_ids()
    print(f"Loaded {len(deleted_ids)} blocked race IDs from 'deleted_races'.")
    scrape_ne_championships(deleted_ids)
    scrape_esk_valley(deleted_ids)
    scrape_lakeland_classics(deleted_ids)
    scrape_fra_races(deleted_ids)
    scrape_sientries_to_staging()
    print("--- Done! Check your Firebase Console -> Firestore ---")

