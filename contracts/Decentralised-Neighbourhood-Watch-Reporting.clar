(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-already-verified (err u104))
(define-constant err-insufficient-reputation (err u105))
(define-constant err-report-expired (err u106))
(define-constant err-already-voted (err u107))
(define-constant err-invalid-status (err u108))

(define-data-var next-report-id uint u1)
(define-data-var min-verification-threshold uint u3)
(define-data-var report-expiry-blocks uint u1440)
(define-data-var min-reporter-reputation int 0)
(define-data-var governance-voting-period uint u720)

(define-map incident-reports
    { report-id: uint }
    {
        reporter: principal,
        location: (string-ascii 100),
        incident-type: (string-ascii 50),
        description: (string-ascii 500),
        severity: uint,
        timestamp: uint,
        status: (string-ascii 20),
        verifications: uint,
        rejections: uint,
        reward-pool: uint,
    }
)

(define-map user-reputation
    { user: principal }
    {
        reputation-score: int,
        total-reports: uint,
        verified-reports: uint,
        last-activity: uint,
    }
)

(define-map report-verifications
    {
        report-id: uint,
        verifier: principal,
    }
    {
        verification-type: bool,
        timestamp: uint,
        stake-amount: uint,
    }
)

(define-map governance-proposals
    { proposal-id: uint }
    {
        proposer: principal,
        proposal-type: (string-ascii 50),
        description: (string-ascii 300),
        target-value: uint,
        votes-for: uint,
        votes-against: uint,
        voting-ends: uint,
        executed: bool,
    }
)

(define-map proposal-votes
    {
        proposal-id: uint,
        voter: principal,
    }
    {
        vote: bool,
        weight: uint,
    }
)

(define-data-var next-proposal-id uint u1)

(define-private (get-user-reputation (user principal))
    (default-to {
        reputation-score: 0,
        total-reports: u0,
        verified-reports: u0,
        last-activity: u0,
    }
        (map-get? user-reputation { user: user })
    )
)

(define-private (update-user-reputation
        (user principal)
        (score-change int)
        (report-increment uint)
        (verified-increment uint)
    )
    (let (
            (current-rep (get-user-reputation user))
            (new-score (+ (get reputation-score current-rep) score-change))
        )
        (map-set user-reputation { user: user } {
            reputation-score: new-score,
            total-reports: (+ (get total-reports current-rep) report-increment),
            verified-reports: (+ (get verified-reports current-rep) verified-increment),
            last-activity: stacks-block-height,
        })
        (ok new-score)
    )
)

(define-private (calculate-verification-weight (verifier principal))
    (let (
            (rep (get-user-reputation verifier))
            (base-weight u1)
            (bonus-weight (if (> (get reputation-score rep) 100)
                u2
                u0
            ))
        )
        (+ base-weight bonus-weight)
    )
)

(define-private (is-report-expired (report-timestamp uint))
    (> stacks-block-height (+ report-timestamp (var-get report-expiry-blocks)))
)

(define-public (submit-incident-report
        (location (string-ascii 100))
        (incident-type (string-ascii 50))
        (description (string-ascii 500))
        (severity uint)
    )
    (let (
            (reporter tx-sender)
            (report-id (var-get next-report-id))
            (current-rep (get-user-reputation reporter))
        )
        (asserts!
            (>= (get reputation-score current-rep)
                (var-get min-reporter-reputation)
            )
            err-insufficient-reputation
        )
        (asserts! (<= severity u5) err-invalid-input)
        (asserts! (> (len location) u0) err-invalid-input)
        (asserts! (> (len incident-type) u0) err-invalid-input)

        (map-set incident-reports { report-id: report-id } {
            reporter: reporter,
            location: location,
            incident-type: incident-type,
            description: description,
            severity: severity,
            timestamp: stacks-block-height,
            status: "pending",
            verifications: u0,
            rejections: u0,
            reward-pool: (* severity u10),
        })

        (var-set next-report-id (+ report-id u1))
        (unwrap-panic (update-user-reputation reporter 1 u1 u0))
        (ok report-id)
    )
)

(define-public (verify-report
        (report-id uint)
        (is-valid bool)
        (stake-amount uint)
    )
    (let (
            (verifier tx-sender)
            (report (unwrap! (map-get? incident-reports { report-id: report-id })
                err-not-found
            ))
            (verifier-rep (get-user-reputation verifier))
            (verification-weight (calculate-verification-weight verifier))
        )
        (asserts! (not (is-report-expired (get timestamp report)))
            err-report-expired
        )
        (asserts!
            (is-none (map-get? report-verifications {
                report-id: report-id,
                verifier: verifier,
            }))
            err-already-voted
        )
        (asserts! (not (is-eq verifier (get reporter report))) err-unauthorized)
        (asserts! (>= (get reputation-score verifier-rep) 10)
            err-insufficient-reputation
        )
        (asserts! (>= stake-amount u1) err-invalid-input)

        (map-set report-verifications {
            report-id: report-id,
            verifier: verifier,
        } {
            verification-type: is-valid,
            timestamp: stacks-block-height,
            stake-amount: stake-amount,
        })

        (let (
                (new-verifications (if is-valid
                    (+ (get verifications report) verification-weight)
                    (get verifications report)
                ))
                (new-rejections (if (not is-valid)
                    (+ (get rejections report) verification-weight)
                    (get rejections report)
                ))
                (new-status (if (>= new-verifications (var-get min-verification-threshold))
                    "verified"
                    (if (>= new-rejections (var-get min-verification-threshold))
                        "rejected"
                        "pending"
                    )
                ))
            )
            (map-set incident-reports { report-id: report-id }
                (merge report {
                    verifications: new-verifications,
                    rejections: new-rejections,
                    status: new-status,
                })
            )

            (if is-valid
                (unwrap-panic (update-user-reputation verifier 5 u0 u0))
                (unwrap-panic (update-user-reputation verifier 2 u0 u0))
            )

            (if (is-eq new-status "verified")
                (unwrap-panic (update-user-reputation (get reporter report) 10 u0 u1))
                0
            )

            (ok new-status)
        )
    )
)

(define-public (create-governance-proposal
        (proposal-type (string-ascii 50))
        (description (string-ascii 300))
        (target-value uint)
    )
    (let (
            (proposer tx-sender)
            (proposal-id (var-get next-proposal-id))
            (proposer-rep (get-user-reputation proposer))
        )
        (asserts! (>= (get reputation-score proposer-rep) 50)
            err-insufficient-reputation
        )
        (asserts! (> (len proposal-type) u0) err-invalid-input)

        (map-set governance-proposals { proposal-id: proposal-id } {
            proposer: proposer,
            proposal-type: proposal-type,
            description: description,
            target-value: target-value,
            votes-for: u0,
            votes-against: u0,
            voting-ends: (+ stacks-block-height (var-get governance-voting-period)),
            executed: false,
        })

        (var-set next-proposal-id (+ proposal-id u1))
        (ok proposal-id)
    )
)

(define-public (vote-on-proposal
        (proposal-id uint)
        (vote-for bool)
    )
    (let (
            (voter tx-sender)
            (proposal (unwrap! (map-get? governance-proposals { proposal-id: proposal-id })
                err-not-found
            ))
            (voter-rep (get-user-reputation voter))
            (vote-weight (if (> (get reputation-score voter-rep) 20)
                u2
                u1
            ))
        )
        (asserts! (< stacks-block-height (get voting-ends proposal))
            err-report-expired
        )
        (asserts!
            (is-none (map-get? proposal-votes {
                proposal-id: proposal-id,
                voter: voter,
            }))
            err-already-voted
        )
        (asserts! (>= (get reputation-score voter-rep) 5)
            err-insufficient-reputation
        )

        (map-set proposal-votes {
            proposal-id: proposal-id,
            voter: voter,
        } {
            vote: vote-for,
            weight: vote-weight,
        })

        (let (
                (new-votes-for (if vote-for
                    (+ (get votes-for proposal) vote-weight)
                    (get votes-for proposal)
                ))
                (new-votes-against (if (not vote-for)
                    (+ (get votes-against proposal) vote-weight)
                    (get votes-against proposal)
                ))
            )
            (map-set governance-proposals { proposal-id: proposal-id }
                (merge proposal {
                    votes-for: new-votes-for,
                    votes-against: new-votes-against,
                })
            )

            (unwrap-panic (update-user-reputation voter 1 u0 u0))
            (ok {
                votes-for: new-votes-for,
                votes-against: new-votes-against,
            })
        )
    )
)

(define-public (execute-proposal (proposal-id uint))
    (let ((proposal (unwrap! (map-get? governance-proposals { proposal-id: proposal-id })
            err-not-found
        )))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= stacks-block-height (get voting-ends proposal))
            err-unauthorized
        )
        (asserts! (not (get executed proposal)) err-already-verified)
        (asserts! (> (get votes-for proposal) (get votes-against proposal))
            err-unauthorized
        )

        (map-set governance-proposals { proposal-id: proposal-id }
            (merge proposal { executed: true })
        )

        (if (is-eq (get proposal-type proposal) "min-threshold")
            (begin
                (var-set min-verification-threshold (get target-value proposal))
                (ok true)
            )
            (if (is-eq (get proposal-type proposal) "expiry-blocks")
                (begin
                    (var-set report-expiry-blocks (get target-value proposal))
                    (ok true)
                )
                (ok true)
            )
        )
    )
)

(define-read-only (get-report (report-id uint))
    (map-get? incident-reports { report-id: report-id })
)

(define-read-only (get-user-stats (user principal))
    (get-user-reputation user)
)

(define-read-only (get-proposal (proposal-id uint))
    (map-get? governance-proposals { proposal-id: proposal-id })
)

(define-read-only (get-verification
        (report-id uint)
        (verifier principal)
    )
    (map-get? report-verifications {
        report-id: report-id,
        verifier: verifier,
    })
)

(define-read-only (get-contract-info)
    {
        next-report-id: (var-get next-report-id),
        next-proposal-id: (var-get next-proposal-id),
        min-verification-threshold: (var-get min-verification-threshold),
        report-expiry-blocks: (var-get report-expiry-blocks),
        min-reporter-reputation: (var-get min-reporter-reputation),
    }
)
