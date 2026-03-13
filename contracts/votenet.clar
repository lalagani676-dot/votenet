;; VoteNet - Transparent E-Voting for Unions
;; Single-contract implementation. No cross-contract calls or traits.
;; The contract allows an admin to manage union members, create elections,
;; register candidates, and members to cast exactly one vote per election.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and configuration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-OWNER u100)
(define-constant ERR-PAUSED u101)
(define-constant ERR-NOT-MEMBER u102)
(define-constant ERR-ELECTION-NOT-FOUND u103)
(define-constant ERR-ELECTION-CLOSED u104)
(define-constant ERR-ELECTION-NOT-STARTED u105)
(define-constant ERR-ALREADY-VOTED u106)
(define-constant ERR-BAD-WINDOW u107)
(define-constant ERR-EMPTY-CANDIDATES u108)
(define-constant ERR-TOO-MANY-CANDIDATES u109)
(define-constant ERR-INVALID-CANDIDATE u110)

;; Size limits
(define-constant MAX-TITLE 100)
(define-constant MAX-DESCRIPTION 200)
(define-constant MAX-CANDIDATE-NAME 60)
(define-constant MAX-CANDIDATES u50) ;; logical limit for safety (enforced per add)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data variables
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; The deploying principal becomes the contract owner
(define-data-var contract-owner principal tx-sender)

;; System pause switch
(define-data-var paused bool false)

;; Monotonic election id counter (starts at u1)
(define-data-var next-election-id uint u1)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Union members allowlist
(define-map members
  principal
  bool)

;; Elections metadata
(define-map elections
  uint
  (tuple
    (title (string-ascii 100))
    (description (string-ascii 200))
    (start_height uint)
    (end_height uint)
    (is_open bool)
    (candidate_count uint)))

;; Candidates per election
(define-map candidates
  (tuple (election_id uint) (candidate_id uint))
  (tuple (name (string-ascii 60)) (vote_count uint)))

;; Voter receipt to prevent double voting
(define-map has_voted
  (tuple (election_id uint) (voter principal))
  (tuple (did_vote bool)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers (read-only)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-owner)
  (ok (var-get contract-owner)))

(define-read-only (is-owner (who principal))
  (ok (is-eq who (var-get contract-owner))))

(define-read-only (is-paused)
  (ok (var-get paused)))

(define-read-only (is-member? (who principal))
  (match (map-get? members who)
    member-flag (ok member-flag)
    (ok false)))

(define-read-only (get-next-election-id)
  (ok (var-get next-election-id)))

(define-read-only (get-election (election_id uint))
  (match (map-get? elections election_id)
    e (ok e)
    (err ERR-ELECTION-NOT-FOUND)))

(define-read-only (get-candidate (election_id uint) (candidate_id uint))
  (match (map-get? candidates { election_id: election_id, candidate_id: candidate_id })
    c (ok c)
    (err ERR-INVALID-CANDIDATE)))

(define-read-only (has-voted? (election_id uint) (voter principal))
  (match (map-get? has_voted { election_id: election_id, voter: voter })
    r (ok (get did_vote r))
    (ok false)))

(define-read-only (is-election-active (election_id uint))
  (match (map-get? elections election_id)
    e (ok (get is_open e))
    (err ERR-ELECTION-NOT-FOUND)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Admin-only functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (set-paused (flag bool))
  (begin
    (if (not (is-eq tx-sender (var-get contract-owner)))
      (err ERR-NOT-OWNER)
      (if (is-eq (var-get paused) flag)
        (ok flag)
        (begin (var-set paused flag) (ok flag))
      )
    )
  ))

(define-public (add-member (who principal))
  (begin
    (if (not (is-eq tx-sender (var-get contract-owner)))
      (err ERR-NOT-OWNER)
      (if (var-get paused)
        (err ERR-PAUSED)
        (begin
          (map-set members who true)
          (ok true)
        )
      )
    )
  ))

(define-public (remove-member (who principal))
  (begin
    (if (not (is-eq tx-sender (var-get contract-owner)))
      (err ERR-NOT-OWNER)
      (if (var-get paused)
        (err ERR-PAUSED)
        (begin
          (map-delete members who)
          (ok true)
        )
      )
    )
  ))

(define-public (create-election
  (title (string-ascii 100))
  (description (string-ascii 200))
  (start_height uint)
  (end_height uint))
  (begin
    (if (not (is-eq tx-sender (var-get contract-owner)))
      (err ERR-NOT-OWNER)
      (if (var-get paused)
        (err ERR-PAUSED)
        (if (or (> start_height end_height) (is-eq end_height u0))
          (err ERR-BAD-WINDOW)
          (let
            (
              (eid (var-get next-election-id))
            )
            (begin
              (map-set elections eid
                {
                  title: title,
                  description: description,
                  start_height: start_height,
                  end_height: end_height,
                  is_open: true,
                  candidate_count: u0
                })
              (var-set next-election-id (+ eid u1))
              (ok eid)
            )
          )
        )
      )
    )
  ))

(define-public (close-election (election_id uint))
  (begin
    (if (not (is-eq tx-sender (var-get contract-owner)))
      (err ERR-NOT-OWNER)
      (if (var-get paused)
        (err ERR-PAUSED)
        (match (map-get? elections election_id)
          e
          (begin
            (map-set elections election_id
              {
                title: (get title e),
                description: (get description e),
                start_height: (get start_height e),
                end_height: (get end_height e),
                is_open: false,
                candidate_count: (get candidate_count e)
              })
            (ok true)
          )
          (err ERR-ELECTION-NOT-FOUND)
        )
      )
    )
  ))

(define-public (add-candidate
  (election_id uint)
  (candidate_id uint)
  (name (string-ascii 60)))
  (begin
    (if (not (is-eq tx-sender (var-get contract-owner)))
      (err ERR-NOT-OWNER)
      (if (var-get paused)
        (err ERR-PAUSED)
        (match (map-get? elections election_id)
          e
          (let
            (
              (count (get candidate_count e))
            )
            (if (not (get is_open e))
              (err ERR-ELECTION-CLOSED)
              (if (>= count MAX-CANDIDATES)
                (err ERR-TOO-MANY-CANDIDATES)
                (begin
                  (map-set candidates { election_id: election_id, candidate_id: candidate_id }
                    { name: name, vote_count: u0 })
                  (map-set elections election_id
                    {
                      title: (get title e),
                      description: (get description e),
                      start_height: (get start_height e),
                      end_height: (get end_height e),
                      is_open: (get is_open e),
                      candidate_count: (+ count u1)
                    })
                  (ok candidate_id)
                )
              )
            )
          )
          (err ERR-ELECTION-NOT-FOUND)
        )
      )
    )
  ))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Member functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (cast-vote (election_id uint) (candidate_id uint))
  (begin
    (if (var-get paused)
      (err ERR-PAUSED)
      (match (map-get? members tx-sender)
        m
        (if (not m)
          (err ERR-NOT-MEMBER)
          (match (map-get? elections election_id)
            e
            (if (not (get is_open e))
              (err ERR-ELECTION-CLOSED)
              (match (map-get? has_voted { election_id: election_id, voter: tx-sender })
                r
                (if (get did_vote r)
                  (err ERR-ALREADY-VOTED)
                  (match (map-get? candidates { election_id: election_id, candidate_id: candidate_id })
                    c
                    (begin
                      (map-set candidates { election_id: election_id, candidate_id: candidate_id }
                        { name: (get name c), vote_count: (+ u1 (get vote_count c)) })
                      (map-set has_voted { election_id: election_id, voter: tx-sender } { did_vote: true })
                      (ok true)
                    )
                    (err ERR-INVALID-CANDIDATE)
                  )
                )
                (match (map-get? candidates { election_id: election_id, candidate_id: candidate_id })
                  c2
                  (begin
                    (map-set candidates { election_id: election_id, candidate_id: candidate_id }
                      { name: (get name c2), vote_count: (+ u1 (get vote_count c2)) })
                    (map-set has_voted { election_id: election_id, voter: tx-sender } { did_vote: true })
                    (ok true)
                  )
                  (err ERR-INVALID-CANDIDATE)
                )
              )
            )
            (err ERR-ELECTION-NOT-FOUND)
          )
        )
        (err ERR-NOT-MEMBER)
      )
    )
  ))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Additional read-only helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-election-window (election_id uint))
  (match (map-get? elections election_id)
    e (ok { start: (get start_height e), end: (get end_height e), open: (get is_open e) })
    (err ERR-ELECTION-NOT-FOUND)))

(define-read-only (get-candidate-count (election_id uint))
  (match (map-get? elections election_id)
    e (ok (get candidate_count e))
    (err ERR-ELECTION-NOT-FOUND)))

(define-read-only (is-valid-candidate (election_id uint) (candidate_id uint))
  (match (map-get? candidates { election_id: election_id, candidate_id: candidate_id })
    cand (ok true)
    (ok false)))

(define-read-only (who-am-i)
  (ok tx-sender))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End of contract
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
