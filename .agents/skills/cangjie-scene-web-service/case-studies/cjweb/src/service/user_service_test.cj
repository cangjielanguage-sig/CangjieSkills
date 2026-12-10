package cjweb.service

import cjweb.errors.*
import cjweb.store.*

func newService(): UserService {
    return UserService(UserStore())
}

@Test
func createAssignsIncreasingIds() {
    let svc = newService()
    let a = svc.create("Alice", "alice@example.com")
    let b = svc.create("Bob", "bob@example.com")
    @Expect(a.id, 1)
    @Expect(b.id, 2)
    @Expect(svc.total(), 2)
}

@Test
func createTrimsInput() {
    let svc = newService()
    let u = svc.create("  Alice  ", " alice@example.com ")
    @Expect(u.name, "Alice")
    @Expect(u.email, "alice@example.com")
}

@Test
func duplicateEmailIsConflictNotValidation() {
    let svc = newService()
    svc.create("Alice", "alice@example.com")
    try {
        svc.create("Alice2", "ALICE@example.com")
        @Fail("重复邮箱应当被拒绝")
    } catch (e: AppException) {
        match (e.kind) {
            case AlreadyExists => ()
            case _ => @Fail("应当是 AlreadyExists")
        }
    }
}

/** 校验失败要一次返回全部字段问题，而不是一个一个挤牙膏。 */
@Test
func validationCollectsAllFieldIssues() {
    let svc = newService()
    try {
        svc.create("", "not-an-email")
        @Fail("非法输入应当被拒绝")
    } catch (e: AppException) {
        @Expect(e.violations.size, 2)
        match (e.kind) {
            case InvalidArgument => ()
            case _ => @Fail("应当是 InvalidArgument")
        }
    }
}

@Test
func getMissingUserIsNotFound() {
    let svc = newService()
    try {
        svc.get(999)
        @Fail("应当抛出 NotFound")
    } catch (e: AppException) {
        match (e.kind) {
            case NotFound => ()
            case _ => @Fail("应当是 NotFound")
        }
    }
}

@Test
func removeIsIdempotentOnlyOnce() {
    let svc = newService()
    let u = svc.create("Alice", "alice@example.com")
    svc.remove(u.id)
    @ExpectThrows[AppException](svc.remove(u.id))
}

@Test
func removedEmailCanBeReused() {
    let svc = newService()
    let u = svc.create("Alice", "alice@example.com")
    svc.remove(u.id)
    let again = svc.create("Alice", "alice@example.com")
    @Expect(again.id, 2)
}

@Test
func listRejectsOutOfRangeLimit() {
    let svc = newService()
    @ExpectThrows[AppException](svc.list(0, 0))
    @ExpectThrows[AppException](svc.list(101, 0))
    @ExpectThrows[AppException](svc.list(10, -1))
}

@Test
func listPaginates() {
    let svc = newService()
    for (i in 0..5) {
        svc.create("u${i}", "u${i}@example.com")
    }
    @Expect(svc.list(2, 0).size, 2)
    @Expect(svc.list(2, 4).size, 1)
    @Expect(svc.list(10, 10).size, 0)
}
