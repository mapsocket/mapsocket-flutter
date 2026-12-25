// API-shaped JSON as the native SDKs hand it over (they pass the API response through).

const trackResultJson = <String, Object?>{
  'user': {
    'userId': 'courier-118',
    'deviceId': 'device-1',
    'description': 'Van 3',
    'location': {
      'type': 'Point',
      'coordinates': [-122.4194, 37.7749],
    },
    'accuracy': 12.5,
    'stopped': false,
    'geofenceIds': ['gf_1'],
    'geofences': [
      {
        'id': 'gf_1',
        'tag': 'store',
        'externalId': 'sf-01',
        'description': 'SF store',
        'metadata': {'zone': 'north'},
      },
    ],
    'place': {
      'id': 'pl_1',
      'name': 'Blue Bottle',
      'chain': {'slug': 'blue-bottle', 'name': 'Blue Bottle Coffee'},
      'categories': ['coffee-shop'],
    },
    'country': {'type': 'country', 'code': 'US', 'name': 'United States', 'flag': '🇺🇸', 'allowed': true},
    'state': {'type': 'state', 'code': 'CA', 'name': 'California'},
    'metadata': {'shift': 2},
    'recordedAt': '2026-12-11T09:59:58.000Z',
    'lastSeenAt': '2026-12-11T10:00:00.000Z',
    'updatedAt': '2026-12-11T10:00:00.000Z',
    'fraud': {
      'passed': true,
      'device': {
        'platform': 'ios',
        'verdict': 'passed',
        'attestedAt': '2026-12-11T09:00:00.000Z',
        'expiresAt': '2026-12-12T09:00:00.000Z',
      },
    },
  },
  'events': [
    {
      'id': 'evt_1',
      'type': 'user.entered_geofence',
      'userId': 'courier-118',
      'deviceId': 'device-1',
      'geofence': {'id': 'gf_1', 'tag': 'store', 'externalId': 'sf-01', 'description': 'SF store'},
      'location': {
        'type': 'Point',
        'coordinates': [-122.4194, 37.7749],
      },
      'accuracy': 12.5,
      'confidence': 3,
      'createdAt': '2026-12-11T10:00:00.000Z',
      'actualCreatedAt': '2026-12-11T10:00:01.000Z',
    },
    {
      'id': 'evt_2',
      'type': 'user.teleported',
      'userId': 'courier-118',
      'createdAt': '2026-12-11T10:00:00.000Z',
    },
  ],
  'geofences': [
    {
      'id': 'gf_1',
      'type': 'circle',
      'tag': 'store',
      'externalId': 'sf-01',
      'description': 'SF store',
      'radius': 100,
      'center': {
        'type': 'Point',
        'coordinates': [-122.4194, 37.7749],
      },
      'geometry': {
        'type': 'Point',
        'coordinates': [-122.4194, 37.7749],
      },
      'enabled': true,
      'dwellThresholdMinutes': 5,
      'futureField': 'kept in raw',
    },
  ],
  'place': {'id': 'pl_1', 'name': 'Blue Bottle'},
  'country': {'type': 'country', 'code': 'US', 'name': 'United States'},
  'state': null,
};

const tripResultJson = <String, Object?>{
  'trip': {
    'id': 'trp_1',
    'externalId': 'order-42',
    'userId': 'courier-118',
    'mode': 'car',
    'status': 'started',
    'destinationGeofenceTag': 'store',
    'destinationGeofenceExternalId': 'sf-01',
    'destinationLocation': {
      'type': 'Point',
      'coordinates': [-122.4, 37.7],
    },
    'approachingThreshold': 5,
    'scheduledArrivalAt': '2026-12-11T11:00:00.000Z',
    'metadata': {'priority': 'high'},
    'eta': {'duration': 12.5, 'distance': 4200, 'source': 'routing'},
    'delay': {'scheduledArrivalTimeDelay': -3, 'delayed': false},
    'startedAt': '2026-12-11T10:00:00.000Z',
  },
  'events': [
    {
      'id': 'evt_9',
      'type': 'user.started_trip',
      'userId': 'courier-118',
      'trip': {'id': 'trp_1'}
    },
  ],
};
