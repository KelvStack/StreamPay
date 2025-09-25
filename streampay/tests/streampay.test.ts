
import { describe, expect, it, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const employer1 = accounts.get("wallet_1")!;
const employer2 = accounts.get("wallet_2")!;
const employee1 = accounts.get("wallet_3")!;
const employee2 = accounts.get("wallet_4")!;

const CONTRACT_NAME = "streampay";

// Test constants matching contract constants
const FREQ_WEEKLY = 1;
const FREQ_BIWEEKLY = 2;
const FREQ_MONTHLY = 3;
const STATUS_ACTIVE = 1;
const STATUS_PAUSED = 2;
const STATUS_CANCELLED = 3;

describe("StreamPay Contract - Core Functionality", () => {
  beforeEach(() => {
    simnet.setEpoch("3.0");
  });

  describe("Contract Initialization", () => {
    it("initializes with correct owner", () => {
      // Test that contract owner functions work correctly
      const { result } = simnet.callPublicFn(
        CONTRACT_NAME,
        "authorize-token",
        [
          Cl.principal(deployer),
          Cl.stringAscii("TEST")
        ],
        deployer
      );
      expect(result).toBeOk(Cl.bool(true));
    });

    it("starts with next-stream-id of 1", () => {
      const { result } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-next-stream-id",
        [],
        deployer
      );
      expect(result).toBeUint(1);
    });

    it("has correct error constants", () => {
      // Test by triggering known errors
      const { result } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(0), // Invalid amount
          Cl.uint(FREQ_WEEKLY),
          Cl.uint(10),
          Cl.none()
        ],
        employer1
      );
      expect(result).toBeErr(Cl.uint(101)); // ERR_INVALID_AMOUNT
    });
  });

  describe("Stream Creation", () => {
    it("creates a basic STX stream successfully", () => {
      const { result } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(1000000), // 1 STX
          Cl.uint(FREQ_WEEKLY),
          Cl.uint(4), // 4 payments
          Cl.none()
        ],
        employer1
      );
      expect(result).toBeOk(Cl.uint(1)); // Returns stream ID 1
    });

    it("increments stream ID for subsequent streams", () => {
      // Create first stream
      simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(1000000),
          Cl.uint(FREQ_WEEKLY),
          Cl.uint(4),
          Cl.none()
        ],
        employer1
      );

      // Create second stream
      const { result } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee2),
          Cl.uint(2000000),
          Cl.uint(FREQ_MONTHLY),
          Cl.uint(12),
          Cl.none()
        ],
        employer2
      );
      expect(result).toBeOk(Cl.uint(2)); // Returns stream ID 2
    });

    it("validates amount must be greater than 0", () => {
      const { result } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(0), // Invalid amount
          Cl.uint(FREQ_WEEKLY),
          Cl.uint(4),
          Cl.none()
        ],
        employer1
      );
      expect(result).toBeErr(Cl.uint(101)); // ERR_INVALID_AMOUNT
    });

    it("validates total payments must be greater than 0", () => {
      const { result } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(1000000),
          Cl.uint(FREQ_WEEKLY),
          Cl.uint(0), // Invalid total payments
          Cl.none()
        ],
        employer1
      );
      expect(result).toBeErr(Cl.uint(106)); // ERR_INVALID_DURATION
    });

    it("validates frequency must be valid (weekly/biweekly/monthly)", () => {
      const { result } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(1000000),
          Cl.uint(99), // Invalid frequency
          Cl.uint(4),
          Cl.none()
        ],
        employer1
      );
      expect(result).toBeErr(Cl.uint(106)); // ERR_INVALID_DURATION
    });

    it("accepts all valid frequencies", () => {
      // Weekly
      const { result: weeklyResult } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(1000000),
          Cl.uint(FREQ_WEEKLY),
          Cl.uint(4),
          Cl.none()
        ],
        employer1
      );
      expect(weeklyResult).toBeOk(Cl.uint(1));

      // Biweekly
      const { result: biweeklyResult } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(1000000),
          Cl.uint(FREQ_BIWEEKLY),
          Cl.uint(4),
          Cl.none()
        ],
        employer1
      );
      expect(biweeklyResult).toBeOk(Cl.uint(2));

      // Monthly
      const { result: monthlyResult } = simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(1000000),
          Cl.uint(FREQ_MONTHLY),
          Cl.uint(4),
          Cl.none()
        ],
        employer1
      );
      expect(monthlyResult).toBeOk(Cl.uint(3));
    });
  });

  describe("Stream Data Retrieval", () => {
    beforeEach(() => {
      // Create a test stream for each test
      simnet.callPublicFn(
        CONTRACT_NAME,
        "create-stream",
        [
          Cl.principal(employee1),
          Cl.uint(5000000), // 5 STX
          Cl.uint(FREQ_MONTHLY),
          Cl.uint(6), // 6 payments
          Cl.none()
        ],
        employer1
      );
    });

    it("retrieves stream data correctly", () => {
      const { result } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-stream",
        [Cl.uint(1)],
        deployer
      );

      expect(result).toBeSome(
        Cl.tuple({
          employer: Cl.principal(employer1),
          employee: Cl.principal(employee1),
          "amount-per-payment": Cl.uint(5000000),
          frequency: Cl.uint(FREQ_MONTHLY),
          "start-block": Cl.uint(simnet.blockHeight),
          "total-payments": Cl.uint(6),
          "payments-made": Cl.uint(0),
          status: Cl.uint(STATUS_ACTIVE),
          "token-contract": Cl.none(),
          "created-at": Cl.uint(simnet.blockHeight)
        })
      );
    });

    it("returns none for non-existent stream", () => {
      const { result } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-stream",
        [Cl.uint(999)],
        deployer
      );
      expect(result).toBeNone();
    });

    it("calculates stream status correctly", () => {
      const { result } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-stream-status",
        [Cl.uint(1)],
        deployer
      );

      expect(result).toBeOk(
        Cl.tuple({
          status: Cl.uint(STATUS_ACTIVE),
          "payments-made": Cl.uint(0),
          "total-payments": Cl.uint(6),
          "payments-remaining": Cl.uint(6),
          "total-amount": Cl.uint(30000000), // 6 * 5 STX
          "amount-paid": Cl.uint(0),
          "amount-remaining": Cl.uint(30000000)
        })
      );
    });

    it("returns error for non-existent stream status", () => {
      const { result } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-stream-status",
        [Cl.uint(999)],
        deployer
      );
      // The function returns (err (err u102)) due to double error wrapping
      expect(result).toBeErr(Cl.error(Cl.uint(102))); // ERR_STREAM_NOT_FOUND
    });
  });

  describe("Employee and Employer Stream Lists", () => {
    it("tracks employee streams correctly", () => {
      // Create streams for employee1
      simnet.callPublicFn(CONTRACT_NAME, "create-stream",
        [Cl.principal(employee1), Cl.uint(1000000), Cl.uint(FREQ_WEEKLY), Cl.uint(4), Cl.none()],
        employer1
      );
      simnet.callPublicFn(CONTRACT_NAME, "create-stream",
        [Cl.principal(employee1), Cl.uint(2000000), Cl.uint(FREQ_MONTHLY), Cl.uint(12), Cl.none()],
        employer2
      );

      const { result } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-employee-streams",
        [Cl.principal(employee1)],
        deployer
      );

      expect(result).toBeSome(
        Cl.tuple({
          "stream-ids": Cl.list([Cl.uint(1), Cl.uint(2)])
        })
      );
    });

    it("tracks employer streams correctly", () => {
      // Create streams for employer1
      simnet.callPublicFn(CONTRACT_NAME, "create-stream",
        [Cl.principal(employee1), Cl.uint(1000000), Cl.uint(FREQ_WEEKLY), Cl.uint(4), Cl.none()],
        employer1
      );
      simnet.callPublicFn(CONTRACT_NAME, "create-stream",
        [Cl.principal(employee2), Cl.uint(2000000), Cl.uint(FREQ_MONTHLY), Cl.uint(12), Cl.none()],
        employer1
      );

      const { result } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-employer-streams",
        [Cl.principal(employer1)],
        deployer
      );

      expect(result).toBeSome(
        Cl.tuple({
          "stream-ids": Cl.list([Cl.uint(1), Cl.uint(2)])
        })
      );
    });

    it("returns none for principals with no streams", () => {
      const { result: employeeResult } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-employee-streams",
        [Cl.principal(employee2)],
        deployer
      );
      expect(employeeResult).toBeNone();

      const { result: employerResult } = simnet.callReadOnlyFn(
        CONTRACT_NAME,
        "get-employer-streams",
        [Cl.principal(employer2)],
        deployer
      );
      expect(employerResult).toBeNone();
    });
  });
});
