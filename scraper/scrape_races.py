import hashlib
import json
import os
import re
from datetime import datetime, timezone
from typing import Dict, List, Set

import firebase_admin
import requests
from bs4 import BeautifulSoup
from firebase_admin import credentials, firestore
from os_grid_converter import grid_ref_to_latlon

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
    """Skips deleted IDs, converts OS Grid Ref to Lat/Lng if needed, and upserts into Firestore 'races'."""
    race_id = race_data['id']
    if race_id in deleted_ids:
        print(f"Skipping {race_data['name']} ({race_id}): in deleted_races blocklist")
        return

    if 'latitude' not in race_data or 'longitude' not in race_data:
        coords = grid_ref_to_latlon(race_data.get('osGridRef', ''))
        if not coords:
            print(f"Skipping {race_data['name']}: invalid OS Grid Ref")
            return
        race_data['latitude'], race_data['longitude'] = coords

    db.collection('races').document(race_id).set(race_data, merge=True)
    print(f"Synced live race: {race_data['name']} ({race_data.get('osGridRef') or 'coords'})")


def seed_north_east_and_lakes_fixtures(deleted_ids: Set[str]):
    """Seeds real North East, Cumbria & North Yorkshire fell/trail races using OS Grid Refs."""
    fixtures = [
        {
            'id': 'cheviot-goat-ultra-2027',
            'name': 'The Cheviot Goat Winter Ultra',
            'date': '2027-01-16T06:00:00',
            'county': 'Northumberland',
            'fraCategory': 'AL',
            'distanceKm': 88.5,
            'climbMeters': 3600,
            'osGridRef': 'NT 954 198',
            'entryOnDay': False,
            'entryMethod': 'Pre-entry (SiEntries)',
            'entriesOpenDate': '2026-08-01',
            'organisingClub': 'Cold Brew Events',
            'routeMapUrl': 'https://fellrunner.org.uk',
            'entryUrl': 'https://sientries.co.uk',
        },
        {
            'id': 'simonside-cairns-2027',
            'name': 'Simonside Cairns Fell Race',
            'date': '2027-01-24T11:00:00',
            'county': 'Northumberland',
            'fraCategory': 'BM',
            'distanceKm': 17.7,
            'climbMeters': 550,
            'osGridRef': 'NU 058 016',
            'entryOnDay': True,
            'entryMethod': 'Entry on the Day',
            'organisingClub': 'Northumberland Fell Runners',
            'routeMapUrl': 'https://fellrunner.org.uk',
            'entryUrl': 'https://fellrunner.org.uk',
            'championship': 'North East Champs',
        },
        {
            'id': 'windy-gyle-fell-race',
            'name': 'Windy Gyle Fell Race',
            'date': '2027-02-07T11:00:00',
            'county': 'Northumberland',
            'fraCategory': 'AL',
            'distanceKm': 24.0,
            'climbMeters': 915,
            'osGridRef': 'NT 878 124',
            'entryOnDay': True,
            'entryMethod': 'Entry on the Day',
            'organisingClub': 'Northumberland Fell Runners',
            'routeMapUrl': 'https://fellrunner.org.uk',
            'entryUrl': 'https://fellrunner.org.uk',
            'championship': 'North East Champs',
        },
        {
            'id': 'high-cup-nick-2027',
            'name': 'High Cup Nick Fell Race',
            'date': '2027-02-27T11:30:00',
            'county': 'Cumbria',
            'fraCategory': 'BM',
            'distanceKm': 15.0,
            'climbMeters': 457,
            'osGridRef': 'NY 712 204',
            'entryOnDay': False,
            'entryMethod': 'Pre-entry (SiEntries)',
            'entriesOpenDate': '2026-12-01',
            'organisingClub': 'Morgan Donnelly / Eden Runners',
            'maleRecord': '56:41 (Morgan Donnelly, 2012)',
            'femaleRecord': '1:05:32 (Scout Adkin, 2022)',
            'routeMapUrl': 'https://fellrunner.org.uk',
            'entryUrl': 'https://sientries.co.uk',
            'championship': 'North East Champs',
        },
        {
            'id': 'gisborough-moors-2027',
            'name': 'Gisborough Moors Fell Race',
            'date': '2027-03-14T10:30:00',
            'county': 'North Yorkshire',
            'fraCategory': 'BL',
            'distanceKm': 20.0,
            'climbMeters': 790,
            'osGridRef': 'NZ 614 156',
            'entryOnDay': True,
            'entryMethod': 'Pre-entry & EOD',
            'organisingClub': 'Esk Valley Fell Club',
            'maleRecord': '1:24:18 (Jethro Lennox, 2011)',
            'femaleRecord': '1:39:04 (Katie Walshaw, 2015)',
            'routeMapUrl': 'https://eskvalleyfellclub.org',
            'entryUrl': 'https://eskvalleyfellclub.org',
            'championship': 'Esk Valley Series',
        },
        {
            'id': 'commondale-clart-2027',
            'name': 'Commondale Clart',
            'date': '2027-03-28T10:30:00',
            'county': 'North Yorkshire',
            'fraCategory': 'BS',
            'distanceKm': 9.0,
            'climbMeters': 260,
            'osGridRef': 'NZ 662 103',
            'entryOnDay': True,
            'entryMethod': 'Entry on the Day',
            'organisingClub': 'Esk Valley Fell Club',
            'routeMapUrl': 'https://eskvalleyfellclub.org',
            'entryUrl': 'https://eskvalleyfellclub.org',
            'championship': 'Esk Valley Series',
        },
    ]

    for fixture in fixtures:
        upsert_live_race(fixture, deleted_ids)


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
    """Parses live race tables from eskvalleyfellclub.org/races/."""
    url = 'https://eskvalleyfellclub.org'
    try:
        resp = requests.get(url, headers=HEADERS, timeout=20)
        resp.raise_for_status()
        soup = BeautifulSoup(resp.text, 'html.parser')

        count = 0
        for row in soup.select('table tr'):
            cols = [c.get_text(' ', strip=True) for c in row.find_all(['td', 'th'])]
            if len(cols) < 2:
                continue

            dt = None
            for fmt in ('%d/%m/%Y', '%d-%m-%Y', '%d %b %Y', '%d %B %Y'):
                try:
dt = datetime.strptime(cols[0], fmt).replace(hour=10, minute=30)
break
except ValueError:
continue
title = cols[1].strip()
if not dt or len(title) < 3:
continue
row_text = ' '.join(cols)
link_tag = row.find('a', href=True)
entry_url = link_tag['href'] if link_tag else url
is_sientries = 'sientries' in entry_url.lower()
cat_match = re.search(r'\b([ABC][SML])\b', row_text)
fra_cat = cat_match.group(1) if cat_match else 'BM'
grid_match = re.search(r'\b([A-Z]{2}\s*\d{3}\s*\d{3})\b', row_text)
grid_ref = grid_match.group(1) if grid_match else ''
coords = grid_ref_to_latlon(grid_ref) if grid_ref else (54.452, -1.055)
lat, lon = coords if coords else (54.452, -1.055)
race_id = make_race_id('evfc', title, dt.strftime('%Y-%m-%d'))
upsert_live_race({
'id': race_id,
'name': title,
'date': dt.isoformat(),
'county': 'North Yorkshire',
'fraCategory': fra_cat,
'distanceKm': 12.0,
'climbMeters': 450,
'osGridRef': grid_ref,
'latitude': lat,
'longitude': lon,
'entryOnDay': not is_sientries,
'entryMethod': 'Pre-entry (SiEntries)' if is_sientries else 'Entry on the Day',
'organisingClub': 'Esk Valley Fell Club',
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
for link in soup.find_all('a', href=re.compile(r'event.php?event_id=\d+')):
title = link.get_text(strip=True)
href = link['href']
if not title or len(title) < 4:
continue
event_id_match = re.search(r'event_id=(\d+)', href)
if not event_id_match:
continue
doc_id = f"sientries_{event_id_match.group(1)}"
full_url = href if href.startswith('http') else f"sientries.co.uk{href.lstrip('/')}"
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
if name == 'main':
print("--- Running FellFinder UK Race Ingestion Pipeline ---")
deleted_ids = get_deleted_race_ids()
print(f"Loaded {len(deleted_ids)} blocked race IDs from 'deleted_races'.")
seed_north_east_and_lakes_fixtures(deleted_ids)
scrape_ne_championships(deleted_ids)
scrape_esk_valley(deleted_ids)
scrape_sientries_to_staging()
print("--- Done! Check your Firebase Console -> Firestore ---")