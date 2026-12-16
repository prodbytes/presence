package presence.auth;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** The profiles and subject links tables, in memory. */
class MemoryProfiles implements Profiles.Store {

    /** subject -> profile ID. */
    final Map<String, String> links = new HashMap<>();

    /** subject -> its email, as linked. */
    final Map<String, String> emails = new HashMap<>();

    /** profile ID -> its last sign-in. */
    final Map<String, Instant> profiles = new HashMap<>();

    /** profile ID -> the profile's owner and identity. */
    final Map<String, Profiles.Profile> details = new HashMap<>();

    @Override
    public boolean create(String id, String ownerSubject, String ownerEmail, String ownerHd, Instant now) {
        if (profiles.putIfAbsent(id, now) != null) {
            return false;
        }
        details.put(id, new Profiles.Profile(id, "", ownerSubject, ownerEmail, ownerHd));
        return true;
    }

    @Override
    public Profiles.Profile profile(String id) {
        return profiles.containsKey(id) ? details.getOrDefault(id, new Profiles.Profile(id, "", "", null, null)) : null;
    }

    @Override
    public String linked(String subject) {
        return links.get(subject);
    }

    @Override
    public boolean link(String subject, String profileId, String email, Instant now) {
        if (links.putIfAbsent(subject, profileId) != null) {
            return false;
        }
        emails.put(subject, email == null ? "" : email);
        return true;
    }

    @Override
    public void relink(String subject, String profileId, String email, Instant now) {
        links.put(subject, profileId);
        emails.put(subject, email == null ? "" : email);
    }

    @Override
    public void unlink(String subject) {
        links.remove(subject);
        emails.remove(subject);
    }

    @Override
    public void delete(String id) {
        profiles.remove(id);
        details.remove(id);
        devices.remove(id);
        leaders.remove(id);
        joins.remove(id);
    }

    @Override
    public List<Profiles.Member> members(String profileId) {
        var result = new ArrayList<Profiles.Member>();
        links.forEach((subject, id) -> {
            if (id.equals(profileId)) {
                result.add(new Profiles.Member(subject, id, emails.getOrDefault(subject, "")));
            }
        });
        return result;
    }

    @Override
    public Profiles.Profile signedIn(String profileId, Instant now) {
        profiles.put(profileId, now);
        return profile(profileId);
    }

    @Override
    public void owner(String profileId, String email, String hd) {
        var p = profile(profileId);
        details.put(profileId, new Profiles.Profile(profileId, p.identityId(), p.ownerSubject(), email, hd));
    }

    @Override
    public Profiles.Profile identity(String profileId, String identityId) {
        var p = profile(profileId);
        if (p != null && !p.hasIdentity()) {
            details.put(profileId, new Profiles.Profile(profileId, identityId, p.ownerSubject(), p.ownerEmail(), p.ownerHd()));
        }
        return profile(profileId);
    }

    /** profile ID -> its devices, in the order they were added. */
    final Map<String, List<String>> devices = new HashMap<>();

    @Override
    public List<String> addDevice(String profileId, String deviceId, int max) {
        var list = devices.computeIfAbsent(profileId, p -> new ArrayList<>());
        if (profiles.containsKey(profileId) && !list.contains(deviceId) && list.size() < max) {
            list.add(deviceId);
        }
        return List.copyOf(list);
    }

    @Override
    public List<String> devices(String profileId) {
        return List.copyOf(devices.getOrDefault(profileId, List.of()));
    }

    @Override
    public List<String> removeDevice(String profileId, String deviceId) {
        var list = devices.computeIfAbsent(profileId, p -> new ArrayList<>());
        list.remove(deviceId);
        return List.copyOf(list);
    }

    /** profile ID -> its leading streamer. */
    final Map<String, Profiles.Leader> leaders = new HashMap<>();

    @Override
    public Profiles.Leader claimLeader(String profileId, String deviceId, long memory, Instant now,
                                       Instant staleBefore) {
        if (!profiles.containsKey(profileId)) {
            return null;
        }
        var current = leaders.get(profileId);
        if (current == null || current.device().equals(deviceId) || current.seenAt().isBefore(staleBefore)
                || (memory > 0 && current.memory() < memory)) {
            leaders.put(profileId, new Profiles.Leader(deviceId, now, memory));
        }
        return leaders.get(profileId);
    }

    @Override
    public Profiles.Leader leader(String profileId) {
        return leaders.get(profileId);
    }

    @Override
    public void dropLeader(String profileId, String deviceId) {
        var current = leaders.get(profileId);
        if (current != null && current.device().equals(deviceId)) {
            leaders.remove(profileId);
        }
    }

    /** profile ID -> the join its owner started. */
    final Map<String, Profiles.Joining> joins = new HashMap<>();

    @Override
    public Profiles.Joining joining(String profileId) {
        return joins.get(profileId);
    }

    @Override
    public boolean startJoining(String profileId, String target, String data) {
        if (!profiles.containsKey(profileId) || joins.containsKey(profileId)) {
            return false;
        }
        joins.put(profileId, new Profiles.Joining(target, data));
        return true;
    }

    @Override
    public void stopJoining(String profileId) {
        joins.remove(profileId);
    }
}
