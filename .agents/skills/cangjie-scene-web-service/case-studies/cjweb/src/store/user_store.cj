package cjweb.store

import cjweb.domain.*
import std.collection.*
import std.sync.*

/**
 * 内存实现的用户仓储。
 *
 * 用 Mutex + 普通 HashMap 而不是 ConcurrentHashMap：
 * 「查邮箱是否重复 + 写入」必须是一个原子动作，
 * 而并发容器只保证单次操作原子，复合操作仍需外部锁。
 */
public class UserStore {
    private let mtx = Mutex()
    private let byId = HashMap<Int64, User>()
    private let emailIndex = HashMap<String, Int64>()
    private var nextId: Int64 = 1

    public func create(name: String, email: String): ?User {
        synchronized(mtx) {
            let key = email.trimAscii().toAsciiLower()
            if (emailIndex.contains(key)) {
                return None
            }
            let user = User(nextId, name.trimAscii(), email.trimAscii())
            byId.add(user.id, user)
            emailIndex.add(key, user.id)
            nextId++
            return user
        }
    }

    public func get(id: Int64): ?User {
        synchronized(mtx) {
            return byId.get(id)
        }
    }

    public func remove(id: Int64): Bool {
        synchronized(mtx) {
            match (byId.remove(id)) {
                case Some(u) =>
                    emailIndex.remove(u.email.toAsciiLower())
                    return true
                case None => return false
            }
        }
    }

    /** 返回快照，调用方拿到的数据不再受锁保护也不会被并发修改。 */
    public func list(limit: Int64, offset: Int64): Array<User> {
        synchronized(mtx) {
            let all = ArrayList<User>()
            var id: Int64 = 1
            while (id < nextId) {
                if (let Some(u) <- byId.get(id)) {
                    all.add(u)
                }
                id++
            }
            let out = ArrayList<User>()
            var i = offset
            while (i < all.size && out.size < limit) {
                out.add(all[i])
                i++
            }
            return out.toArray()
        }
    }

    public func count(): Int64 {
        synchronized(mtx) {
            return byId.size
        }
    }
}
