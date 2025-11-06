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
(define-constant err-alert-cooldown (err u109))
(define-constant err-emergency-only (err u110))
(define-constant err-edit-window (err u111))

(define-data-var next-report-id uint u1)
(define-data-var min-verification-threshold uint u3)
(define-data-var report-expiry-blocks uint u1440)
(define-data-var min-reporter-reputation int 0)
(define-data-var governance-voting-period uint u720)
(define-data-var emergency-alert-cooldown uint u144)
(define-data-var min-emergency-reputation int 200)
(define-data-var next-alert-id uint u1)
(define-data-var report-edit-window uint u50)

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

(define-map emergency-alerts
    { alert-id: uint }
    {
        broadcaster: principal,
        alert-type: (string-ascii 30),
        location: (string-ascii 100),
        description: (string-ascii 300),
        severity-level: uint,
        broadcast-time: uint,
        expires-at: uint,
        active: bool,
        confirmation-count: uint,
    }
)

(define-map user-alert-activity
    { user: principal }
    {
        last-alert-broadcast: uint,
        total-alerts-sent: uint,
        confirmed-alerts: uint,
        false-alerts: uint,
    }
)

(define-map alert-confirmations
    {
        alert-id: uint,
        confirmer: principal,
    }
    {
        confirmed: bool,
        timestamp: uint,
    }
)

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

(define-private (get-user-alert-activity (user principal))
    (default-to {
        last-alert-broadcast: u0,
        total-alerts-sent: u0,
        confirmed-alerts: u0,
        false-alerts: u0,
    }
        (map-get? user-alert-activity { user: user })
    )
)

(define-private (is-alert-on-cooldown (user principal))
    (let ((activity (get-user-alert-activity user)))
        (<
            (+ (get last-alert-broadcast activity)
                (var-get emergency-alert-cooldown)
            )
            stacks-block-height
        )
    )
)

(define-private (is-alert-expired (alert-expires uint))
    (> stacks-block-height alert-expires)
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

(define-public (broadcast-emergency-alert
        (alert-type (string-ascii 30))
        (location (string-ascii 100))
        (description (string-ascii 300))
        (severity-level uint)
    )
    (let (
            (broadcaster tx-sender)
            (alert-id (var-get next-alert-id))
            (broadcaster-rep (get-user-reputation broadcaster))
            (current-activity (get-user-alert-activity broadcaster))
        )
        (asserts!
            (>= (get reputation-score broadcaster-rep)
                (var-get min-emergency-reputation)
            )
            err-insufficient-reputation
        )
        (asserts! (is-alert-on-cooldown broadcaster) err-alert-cooldown)
        (asserts! (<= severity-level u5) err-invalid-input)
        (asserts! (>= severity-level u3) err-emergency-only)
        (asserts! (> (len alert-type) u0) err-invalid-input)
        (asserts! (> (len location) u0) err-invalid-input)
        (asserts! (> (len description) u5) err-invalid-input)

        (let ((alert-duration (if (>= severity-level u5)
                u288
                u144
            )))
            (map-set emergency-alerts { alert-id: alert-id } {
                broadcaster: broadcaster,
                alert-type: alert-type,
                location: location,
                description: description,
                severity-level: severity-level,
                broadcast-time: stacks-block-height,
                expires-at: (+ stacks-block-height alert-duration),
                active: true,
                confirmation-count: u0,
            })

            (map-set user-alert-activity { user: broadcaster }
                (merge current-activity {
                    last-alert-broadcast: stacks-block-height,
                    total-alerts-sent: (+ (get total-alerts-sent current-activity) u1),
                })
            )

            (var-set next-alert-id (+ alert-id u1))
            (unwrap-panic (update-user-reputation broadcaster 5 u0 u0))
            (ok alert-id)
        )
    )
)

(define-public (confirm-emergency-alert
        (alert-id uint)
        (is-confirmed bool)
    )
    (let (
            (confirmer tx-sender)
            (alert (unwrap! (map-get? emergency-alerts { alert-id: alert-id })
                err-not-found
            ))
            (confirmer-rep (get-user-reputation confirmer))
        )
        (asserts! (get active alert) err-invalid-status)
        (asserts! (not (is-alert-expired (get expires-at alert)))
            err-report-expired
        )
        (asserts!
            (is-none (map-get? alert-confirmations {
                alert-id: alert-id,
                confirmer: confirmer,
            }))
            err-already-voted
        )
        (asserts! (not (is-eq confirmer (get broadcaster alert)))
            err-unauthorized
        )
        (asserts! (>= (get reputation-score confirmer-rep) 25)
            err-insufficient-reputation
        )

        (map-set alert-confirmations {
            alert-id: alert-id,
            confirmer: confirmer,
        } {
            confirmed: is-confirmed,
            timestamp: stacks-block-height,
        })

        (let ((new-confirmation-count (if is-confirmed
                (+ (get confirmation-count alert) u1)
                (get confirmation-count alert)
            )))
            (map-set emergency-alerts { alert-id: alert-id }
                (merge alert { confirmation-count: new-confirmation-count })
            )

            (if is-confirmed
                (begin
                    (unwrap-panic (update-user-reputation confirmer 3 u0 u0))
                    (if (>= new-confirmation-count u3)
                        (let ((broadcaster-activity (get-user-alert-activity (get broadcaster alert))))
                            (map-set user-alert-activity { user: (get broadcaster alert) }
                                (merge broadcaster-activity { confirmed-alerts: (+ (get confirmed-alerts broadcaster-activity) u1) })
                            )
                            (unwrap-panic (update-user-reputation (get broadcaster alert) 15 u0
                                u0
                            ))
                            (ok "confirmed")
                        )
                        (ok "pending")
                    )
                )
                (begin
                    (unwrap-panic (update-user-reputation confirmer 1 u0 u0))
                    (ok "rejected")
                )
            )
        )
    )
)

(define-public (deactivate-alert (alert-id uint))
    (let (
            (caller tx-sender)
            (alert (unwrap! (map-get? emergency-alerts { alert-id: alert-id })
                err-not-found
            ))
        )
        (asserts!
            (or
                (is-eq caller (get broadcaster alert))
                (is-eq caller contract-owner)
            )
            err-unauthorized
        )
        (asserts! (get active alert) err-invalid-status)

        (map-set emergency-alerts { alert-id: alert-id }
            (merge alert { active: false })
        )

        (ok true)
    )
)

(define-public (edit-incident-report
        (report-id uint)
        (location (string-ascii 100))
        (incident-type (string-ascii 50))
        (description (string-ascii 500))
    )
    (let (
            (caller tx-sender)
            (report (unwrap! (map-get? incident-reports { report-id: report-id })
                err-not-found
            ))
            (elapsed (- stacks-block-height (get timestamp report)))
        )
        (asserts! (is-eq caller (get reporter report)) err-unauthorized)
        (asserts! (is-eq (get status report) "pending") err-invalid-status)
        (asserts! (not (is-report-expired (get timestamp report)))
            err-report-expired
        )
        (asserts! (<= elapsed (var-get report-edit-window)) err-edit-window)
        (asserts! (> (len location) u0) err-invalid-input)
        (asserts! (> (len incident-type) u0) err-invalid-input)
        (asserts! (> (len description) u5) err-invalid-input)
        (map-set incident-reports { report-id: report-id }
            (merge report {
                location: location,
                incident-type: incident-type,
                description: description,
            })
        )
        (ok true)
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

(define-read-only (get-emergency-alert (alert-id uint))
    (map-get? emergency-alerts { alert-id: alert-id })
)

(define-read-only (get-alert-confirmation
        (alert-id uint)
        (confirmer principal)
    )
    (map-get? alert-confirmations {
        alert-id: alert-id,
        confirmer: confirmer,
    })
)

(define-read-only (get-user-alert-stats (user principal))
    (get-user-alert-activity user)
)

(define-read-only (get-active-alerts)
    {
        next-alert-id: (var-get next-alert-id),
        emergency-cooldown: (var-get emergency-alert-cooldown),
        min-emergency-reputation: (var-get min-emergency-reputation),
    }
)

(define-read-only (get-contract-info)
    {
        next-report-id: (var-get next-report-id),
        next-proposal-id: (var-get next-proposal-id),
        next-alert-id: (var-get next-alert-id),
        min-verification-threshold: (var-get min-verification-threshold),
        report-expiry-blocks: (var-get report-expiry-blocks),
        min-reporter-reputation: (var-get min-reporter-reputation),
        emergency-alert-cooldown: (var-get emergency-alert-cooldown),
        min-emergency-reputation: (var-get min-emergency-reputation),
        report-edit-window: (var-get report-edit-window),
    }
)
