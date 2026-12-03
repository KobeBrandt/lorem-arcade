import 'dart:math';

/// A tiny 2D rigid-body engine for Totter Tower, in the spirit of
/// Box2D Lite: convex polygons, contacts found with the separating axis
/// test and clipped to at most two points, and a sequential impulse
/// solver with warm starting and friction. A body may be made of several
/// convex parts (the L block).
///
/// World units are blocks: a box is 1 x 1. y points up. The engine is
/// pure Dart and fully deterministic: the same steps give the same world.

/// A 2D point or vector.
class V {
  const V(this.x, this.y);

  final double x;
  final double y;

  V operator +(V o) => V(x + o.x, y + o.y);
  V operator -(V o) => V(x - o.x, y - o.y);
  V operator *(double s) => V(x * s, y * s);
  V operator -() => V(-x, -y);

  double dot(V o) => x * o.x + y * o.y;
  double cross(V o) => x * o.y - y * o.x;
  double get length => sqrt(x * x + y * y);

  /// Turned by [angle] radians counter-clockwise.
  V rotate(double angle) {
    final c = cos(angle);
    final s = sin(angle);
    return V(c * x - s * y, s * x + c * y);
  }

  @override
  String toString() => '(${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)})';
}

/// One convex part of a body, counter-clockwise around the body's centre
/// of mass.
class Part {
  Part(this.points) : normals = _normals(points);

  final List<V> points;

  /// Outward normal of the edge from point i to point i + 1.
  final List<V> normals;

  static List<V> _normals(List<V> pts) => [
    for (var i = 0; i < pts.length; i++)
      () {
        final e = pts[(i + 1) % pts.length] - pts[i];
        final l = e.length;
        return V(e.y / l, -e.x / l);
      }(),
  ];
}

/// A rigid body. A static body never moves (its inverse mass is 0).
class Body {
  /// A body made of [polygons], turned by [angle] about the origin of the
  /// polygons' frame, with that origin moved to [position]. Inside, the
  /// parts are shifted so the centre of mass is the body's origin.
  factory Body(
    List<List<V>> polygons, {
    required V position,
    double angle = 0,
    bool isStatic = false,
    double density = 1,
    double friction = 0.7,
    int tag = 0,
  }) {
    var area = 0.0;
    var cx = 0.0;
    var cy = 0.0;
    var inertia = 0.0;
    for (final poly in polygons) {
      for (var i = 0; i < poly.length; i++) {
        final a = poly[i];
        final b = poly[(i + 1) % poly.length];
        final c = a.cross(b);
        area += c / 2;
        cx += (a.x + b.x) * c / 6;
        cy += (a.y + b.y) * c / 6;
        inertia +=
            c *
            (a.x * a.x +
                a.x * b.x +
                b.x * b.x +
                a.y * a.y +
                a.y * b.y +
                b.y * b.y) /
            12;
      }
    }
    final centre = V(cx / area, cy / area);
    final mass = area * density;
    // Inertia about the origin minus the parallel axis part.
    final inertiaC = density * inertia - mass * centre.dot(centre);
    final parts = [
      for (final poly in polygons) Part([for (final p in poly) p - centre]),
    ];
    return Body._(
      parts,
      position: position + centre.rotate(angle),
      angle: angle,
      invMass: isStatic ? 0 : 1 / mass,
      invInertia: isStatic ? 0 : 1 / inertiaC,
      area: area,
      friction: friction,
      tag: tag,
    );
  }

  Body._(
    this.parts, {
    required this.position,
    required this.angle,
    required this.invMass,
    required this.invInertia,
    required this.area,
    required this.friction,
    required this.tag,
  });

  final List<Part> parts;
  final double invMass;
  final double invInertia;
  final double area;
  final double friction;

  /// Free number for the game (the piece kind, for example).
  final int tag;

  V position;
  double angle;
  V velocity = const V(0, 0);
  double spin = 0;

  /// Extra acceleration this step (wind), cleared after each step.
  V push = const V(0, 0);

  /// Biggest impact this body took since the game last read it.
  double impact = 0;

  /// True when it touched another body in the last step.
  bool touching = false;

  bool get isStatic => invMass == 0;

  /// [p] (in the body frame) in world coordinates.
  V toWorld(V p) => position + p.rotate(angle);

  /// Every part's corners in world coordinates.
  List<List<V>> worldParts() => [
    for (final part in parts) [for (final p in part.points) toWorld(p)],
  ];

  double get top {
    var t = -double.infinity;
    for (final part in parts) {
      for (final p in part.points) {
        t = max(t, toWorld(p).y);
      }
    }
    return t;
  }

  double get bottom {
    var b = double.infinity;
    for (final part in parts) {
      for (final p in part.points) {
        b = min(b, toWorld(p).y);
      }
    }
    return b;
  }

  /// Speed of the fastest corner, roughly.
  double get speed => velocity.length + spin.abs() * 0.6;

  Body copy() =>
      Body._(
          parts,
          position: position,
          angle: angle,
          invMass: invMass,
          invInertia: invInertia,
          area: area,
          friction: friction,
          tag: tag,
        )
        ..velocity = velocity
        ..spin = spin
        ..touching = touching;
}

/// A pin that holds a point of [body] at a fixed world point (the
/// seesaw's hinge).
class Pin {
  Pin(this.body, this.anchor)
    : local = (anchor - body.position).rotate(-body.angle);

  Pin._copy(this.body, this.anchor, this.local);

  final Body body;
  final V anchor;
  final V local;
  V _impulse = const V(0, 0);

  // Per step.
  V _r = const V(0, 0);
  double _k11 = 0, _k12 = 0, _k22 = 0;
  V _bias = const V(0, 0);
}

class _Contact {
  _Contact(this.point, this.separation, this.id);

  final V point;
  final double separation;
  final int id;
  double pn = 0;
  double pt = 0;

  // Per step.
  V ra = const V(0, 0);
  V rb = const V(0, 0);
  double massN = 0;
  double massT = 0;
  double bias = 0;
}

class _Arbiter {
  _Arbiter(this.a, this.b, this.normal, this.contacts);

  final Body a;
  final Body b;
  V normal;
  List<_Contact> contacts;
}

/// The physics world.
class PhysicsWorld {
  PhysicsWorld({this.gravity = 10});

  final double gravity;

  final List<Body> bodies = [];
  final List<Pin> pins = [];
  final Map<int, _Arbiter> _arbiters = {};

  static const int iterations = 12;
  static const double _slop = 0.01;
  static const double _biasFactor = 0.2;
  static const double _margin = 0.02;
  static const double linearDamping = 0.1;
  static const double angularDamping = 0.3;

  void add(Body body) => bodies.add(body);

  void remove(Body body) {
    final index = bodies.indexOf(body);
    if (index < 0) return;
    bodies.removeAt(index);
    _arbiters.clear();
    pins.removeWhere((pin) => pin.body == body);
  }

  /// A deep copy, with bodies in the same order.
  PhysicsWorld copy() {
    final world = PhysicsWorld(gravity: gravity);
    final map = <Body, Body>{};
    for (final body in bodies) {
      final c = body.copy();
      map[body] = c;
      world.bodies.add(c);
    }
    for (final pin in pins) {
      world.pins.add(
        Pin._copy(map[pin.body]!, pin.anchor, pin.local)
          .._impulse = pin._impulse,
      );
    }
    _arbiters.forEach((key, arb) {
      world._arbiters[key] = _Arbiter(map[arb.a]!, map[arb.b]!, arb.normal, [
        for (final c in arb.contacts)
          _Contact(c.point, c.separation, c.id)
            ..pn = c.pn
            ..pt = c.pt,
      ]);
    });
    return world;
  }

  /// Moves the world [dt] seconds forward.
  void step(double dt) {
    final invDt = 1 / dt;
    _collide();
    for (final body in bodies) {
      if (body.isStatic) continue;
      body.velocity =
          (body.velocity + (V(body.push.x, body.push.y - gravity)) * dt) *
          (1 / (1 + dt * linearDamping));
      body.spin = body.spin / (1 + dt * angularDamping);
    }
    for (final arb in _arbiters.values) {
      _preStep(arb, invDt);
    }
    for (final pin in pins) {
      _prePin(pin, invDt);
    }
    for (var i = 0; i < iterations; i++) {
      for (final arb in _arbiters.values) {
        _solve(arb);
      }
      for (final pin in pins) {
        _solvePin(pin);
      }
    }
    for (final body in bodies) {
      body.push = const V(0, 0);
      if (body.isStatic) continue;
      body.position = body.position + body.velocity * dt;
      body.angle += body.spin * dt;
    }
  }

  void _collide() {
    for (final body in bodies) {
      body.touching = false;
    }
    final seen = <int>{};
    final n = bodies.length;
    final boxes = [for (final b in bodies) _bounds(b)];
    for (var i = 0; i < n; i++) {
      final a = bodies[i];
      for (var j = i + 1; j < n; j++) {
        final b = bodies[j];
        if (a.isStatic && b.isStatic) continue;
        final ba = boxes[i];
        final bb = boxes[j];
        if (ba[0] > bb[2] + _margin ||
            bb[0] > ba[2] + _margin ||
            ba[1] > bb[3] + _margin ||
            bb[1] > ba[3] + _margin) {
          continue;
        }
        for (var pa = 0; pa < a.parts.length; pa++) {
          for (var pb = 0; pb < b.parts.length; pb++) {
            final key = ((i * 4096 + j) * 8 + pa) * 8 + pb;
            final found = _collidePolygons(a, a.parts[pa], b, b.parts[pb]);
            if (found == null) continue;
            seen.add(key);
            a.touching = true;
            b.touching = true;
            final old = _arbiters[key];
            if (old != null && old.a == a && old.b == b) {
              for (final c in found.contacts) {
                for (final o in old.contacts) {
                  if (o.id == c.id) {
                    c.pn = o.pn;
                    c.pt = o.pt;
                  }
                }
              }
            }
            _arbiters[key] = found;
          }
        }
      }
    }
    _arbiters.removeWhere((key, _) => !seen.contains(key));
  }

  List<double> _bounds(Body body) {
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = -double.infinity, y1 = -double.infinity;
    for (final part in body.parts) {
      for (final p in part.points) {
        final w = body.toWorld(p);
        x0 = min(x0, w.x);
        y0 = min(y0, w.y);
        x1 = max(x1, w.x);
        y1 = max(y1, w.y);
      }
    }
    return [x0, y0, x1, y1];
  }

  /// Deepest-axis search: the edge of [pa] whose normal separates the
  /// parts the most, and that separation.
  static (int, double) _maxSeparation(List<V> pa, List<V> na, List<V> pb) {
    var best = -double.infinity;
    var edge = 0;
    for (var i = 0; i < pa.length; i++) {
      final n = na[i];
      var si = double.infinity;
      for (final v in pb) {
        si = min(si, n.dot(v - pa[i]));
      }
      if (si > best) {
        best = si;
        edge = i;
      }
    }
    return (edge, best);
  }

  _Arbiter? _collidePolygons(Body a, Part partA, Body b, Part partB) {
    final pa = [for (final p in partA.points) a.toWorld(p)];
    final na = [for (final n in partA.normals) n.rotate(a.angle)];
    final pb = [for (final p in partB.points) b.toWorld(p)];
    final nb = [for (final n in partB.normals) n.rotate(b.angle)];
    final (edgeA, sepA) = _maxSeparation(pa, na, pb);
    if (sepA > _margin) return null;
    final (edgeB, sepB) = _maxSeparation(pb, nb, pa);
    if (sepB > _margin) return null;
    final flip = sepB > sepA + 0.005;
    final refPts = flip ? pb : pa;
    final refNs = flip ? nb : na;
    final incPts = flip ? pa : pb;
    final incNs = flip ? na : nb;
    final refEdge = flip ? edgeB : edgeA;
    final normal = refNs[refEdge];
    // Incident edge: the most anti-parallel one.
    var incEdge = 0;
    var minDot = double.infinity;
    for (var i = 0; i < incNs.length; i++) {
      final d = incNs[i].dot(normal);
      if (d < minDot) {
        minDot = d;
        incEdge = i;
      }
    }
    final v1 = refPts[refEdge];
    final v2 = refPts[(refEdge + 1) % refPts.length];
    final tangent = V(-normal.y, normal.x); // along v1 -> v2
    var c1 = incPts[incEdge];
    var c2 = incPts[(incEdge + 1) % incPts.length];
    var id1 = incEdge;
    var id2 = (incEdge + 1) % incPts.length;
    // Clip to the side planes of the reference edge.
    final lo = tangent.dot(v1);
    final hi = tangent.dot(v2);
    final clipped = _clip(c1, c2, id1, id2, tangent, lo, hi);
    if (clipped == null) return null;
    (c1, c2, id1, id2) = clipped;
    final contacts = <_Contact>[];
    final front = normal.dot(v1);
    for (final (c, id) in [(c1, id1), (c2, id2)]) {
      final sep = normal.dot(c) - front;
      if (sep <= _margin) {
        // Contact point on the reference surface.
        final point = c - normal * (sep / 2);
        contacts.add(
          _Contact(point, sep, (flip ? 1000 : 0) + refEdge * 16 + id),
        );
      }
    }
    if (contacts.isEmpty) return null;
    return _Arbiter(a, b, flip ? -normal : normal, contacts);
  }

  /// Clips segment [c1]-[c2] to lo <= t.p <= hi along [t].
  static (V, V, int, int)? _clip(
    V c1,
    V c2,
    int id1,
    int id2,
    V t,
    double lo,
    double hi,
  ) {
    var d1 = t.dot(c1) - lo;
    var d2 = t.dot(c2) - lo;
    if (d1 < 0 && d2 < 0) return null;
    if (d1 < 0) {
      c1 = c1 + (c2 - c1) * (d1 / (d1 - d2));
      id1 += 8;
    } else if (d2 < 0) {
      c2 = c2 + (c1 - c2) * (d2 / (d2 - d1));
      id2 += 8;
    }
    d1 = hi - t.dot(c1);
    d2 = hi - t.dot(c2);
    if (d1 < 0 && d2 < 0) return null;
    if (d1 < 0) {
      c1 = c1 + (c2 - c1) * (d1 / (d1 - d2));
      id1 += 16 * 8;
    } else if (d2 < 0) {
      c2 = c2 + (c1 - c2) * (d2 / (d2 - d1));
      id2 += 16 * 8;
    }
    return (c1, c2, id1, id2);
  }

  void _preStep(_Arbiter arb, double invDt) {
    final a = arb.a;
    final b = arb.b;
    final n = arb.normal;
    final t = V(n.y, -n.x);
    for (final c in arb.contacts) {
      c.ra = c.point - a.position;
      c.rb = c.point - b.position;
      final rnA = c.ra.cross(n);
      final rnB = c.rb.cross(n);
      c.massN =
          1 /
          (a.invMass +
              b.invMass +
              a.invInertia * rnA * rnA +
              b.invInertia * rnB * rnB);
      final rtA = c.ra.cross(t);
      final rtB = c.rb.cross(t);
      c.massT =
          1 /
          (a.invMass +
              b.invMass +
              a.invInertia * rtA * rtA +
              b.invInertia * rtB * rtB);
      c.bias = -_biasFactor * invDt * min(0, c.separation + _slop);
      // Warm start.
      final p = n * c.pn + t * c.pt;
      _apply(a, b, c.ra, c.rb, p);
    }
  }

  static void _apply(Body a, Body b, V ra, V rb, V p) {
    a.velocity = a.velocity - p * a.invMass;
    a.spin -= a.invInertia * ra.cross(p);
    b.velocity = b.velocity + p * b.invMass;
    b.spin += b.invInertia * rb.cross(p);
  }

  static V _relative(Body a, Body b, V ra, V rb) =>
      b.velocity +
      V(-b.spin * rb.y, b.spin * rb.x) -
      a.velocity -
      V(-a.spin * ra.y, a.spin * ra.x);

  void _solve(_Arbiter arb) {
    final a = arb.a;
    final b = arb.b;
    final n = arb.normal;
    final t = V(n.y, -n.x);
    final mu = sqrt(a.friction * b.friction);
    for (final c in arb.contacts) {
      var dv = _relative(a, b, c.ra, c.rb);
      final vn = dv.dot(n);
      var dPn = c.massN * (-vn + c.bias);
      final pn0 = c.pn;
      c.pn = max(pn0 + dPn, 0);
      dPn = c.pn - pn0;
      if (dPn > 0) {
        final hit = dPn * (a.invMass + b.invMass);
        if (hit > a.impact && !a.isStatic) a.impact = hit;
        if (hit > b.impact && !b.isStatic) b.impact = hit;
      }
      _apply(a, b, c.ra, c.rb, n * dPn);

      dv = _relative(a, b, c.ra, c.rb);
      final vt = dv.dot(t);
      var dPt = c.massT * -vt;
      final maxPt = mu * c.pn;
      final pt0 = c.pt;
      c.pt = (pt0 + dPt).clamp(-maxPt, maxPt);
      dPt = c.pt - pt0;
      _apply(a, b, c.ra, c.rb, t * dPt);
    }
  }

  void _prePin(Pin pin, double invDt) {
    final body = pin.body;
    pin._r = pin.local.rotate(body.angle);
    final r = pin._r;
    final m = body.invMass;
    final i = body.invInertia;
    pin._k11 = m + i * r.y * r.y;
    pin._k12 = -i * r.x * r.y;
    pin._k22 = m + i * r.x * r.x;
    final error = pin.anchor - (body.position + r);
    pin._bias = error * (_biasFactor * invDt);
    body.velocity = body.velocity + pin._impulse * m;
    body.spin += i * r.cross(pin._impulse);
  }

  void _solvePin(Pin pin) {
    final body = pin.body;
    final r = pin._r;
    final v = body.velocity + V(-body.spin * r.y, body.spin * r.x);
    final rhs = pin._bias - v;
    final det = pin._k11 * pin._k22 - pin._k12 * pin._k12;
    final p = V(
      (pin._k22 * rhs.x - pin._k12 * rhs.y) / det,
      (-pin._k12 * rhs.x + pin._k11 * rhs.y) / det,
    );
    pin._impulse = pin._impulse + p;
    body.velocity = body.velocity + p * body.invMass;
    body.spin += body.invInertia * r.cross(p);
  }
}
