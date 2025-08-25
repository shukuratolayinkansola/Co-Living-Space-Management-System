;; Co-Living Community Events Contract
;; Manages community events, participation, and engagement tracking

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-EVENT-NOT-FOUND (err u401))
(define-constant ERR-ALREADY-REGISTERED (err u402))
(define-constant ERR-NOT-REGISTERED (err u403))
(define-constant ERR-EVENT-FULL (err u404))
(define-constant ERR-EVENT-EXPIRED (err u405))
(define-constant ERR-INVALID-INPUT (err u406))
(define-constant ERR-REGISTRATION-CLOSED (err u407))
(define-constant ERR-EVENT-CANCELLED (err u408))
(define-constant ERR-INVALID-RATING (err u409))
(define-constant ERR-FEEDBACK-EXISTS (err u410))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Event types
(define-constant EVENT-TYPE-SOCIAL u1)
(define-constant EVENT-TYPE-EDUCATIONAL u2)
(define-constant EVENT-TYPE-RECREATIONAL u3)
(define-constant EVENT-TYPE-MAINTENANCE u4)
(define-constant EVENT-TYPE-MEETING u5)
(define-constant EVENT-TYPE-CELEBRATION u6)
(define-constant EVENT-TYPE-WELLNESS u7)

;; Event status
(define-constant EVENT-STATUS-PLANNED u1)
(define-constant EVENT-STATUS-ACTIVE u2)
(define-constant EVENT-STATUS-COMPLETED u3)
(define-constant EVENT-STATUS-CANCELLED u4)

;; Participation status
(define-constant PARTICIPATION-STATUS-REGISTERED u1)
(define-constant PARTICIPATION-STATUS-ATTENDED u2)
(define-constant PARTICIPATION-STATUS-NO-SHOW u3)
(define-constant PARTICIPATION-STATUS-CANCELLED u4)

;; Data structures
(define-map events uint {
  title: (string-ascii 200),
  description: (string-ascii 1000),
  event-type: uint,
  organizer: principal,
  start-time: uint,
  end-time: uint,
  location: (string-ascii 200),
  max-participants: uint,
  current-participants: uint,
  registration-deadline: uint,
  cost: uint,
  status: uint,
  created-date: uint,
  requirements: (optional (string-ascii 500)),
  supplies-needed: (list 10 (string-ascii 100)),
  tags: (list 5 (string-ascii 50))
})

(define-map event-participants { event-id: uint, participant: principal } {
  registration-date: uint,
  participation-status: uint,
  contribution: (optional (string-ascii 200)),
  dietary-restrictions: (optional (string-ascii 200)),
  special-needs: (optional (string-ascii 200))
})

(define-map event-feedback { event-id: uint, participant: principal } {
  rating: uint,
  feedback: (string-ascii 500),
  suggestions: (optional (string-ascii 300)),
  would-attend-again: bool,
  feedback-date: uint
})

(define-map community-engagement principal {
  total-events-organized: uint,
  total-events-attended: uint,
  total-events-registered: uint,
  no-show-count: uint,
  average-rating-given: uint,
  engagement-score: uint,
  last-activity: uint,
  favorite-event-types: (list 3 uint),
  community-contributions: uint
})

(define-map event-resources { event-id: uint, resource-type: (string-ascii 50) } {
  quantity-needed: uint,
  quantity-pledged: uint,
  contributors: (list 20 principal)
})

(define-map recurring-events uint {
  base-event-id: uint,
  recurrence-pattern: (string-ascii 50), ;; "weekly", "monthly", etc.
  next-occurrence: uint,
  end-recurrence: (optional uint),
  active: bool
})

;; Data variables
(define-data-var next-event-id uint u1)
(define-data-var next-recurring-id uint u1)
(define-data-var min-advance-notice uint u24) ;; 24 hours
(define-data-var max-event-duration uint u480) ;; 20 days in hours
(define-data-var engagement-weight-attendance uint u10)
(define-data-var engagement-weight-organization uint u25)

;; Authorization helpers
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER))

(define-private (is-active-resident (user principal))
  ;; This would typically call the resident management contract
  true)

(define-private (is-event-organizer (event-id uint) (user principal))
  (match (map-get? events event-id)
    event (is-eq (get organizer event) user)
    false))

;; Event creation and management
(define-public (create-event (title (string-ascii 200)) (description (string-ascii 1000)) (event-type uint) (start-time uint) (end-time uint) (location (string-ascii 200)) (max-participants uint) (registration-deadline uint) (cost uint) (requirements (optional (string-ascii 500))) (supplies-needed (list 10 (string-ascii 100))) (tags (list 5 (string-ascii 50))))
  (let ((event-id (var-get next-event-id)))
    (asserts! (is-active-resident tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)
    (asserts! (and (>= event-type EVENT-TYPE-SOCIAL) (<= event-type EVENT-TYPE-WELLNESS)) ERR-INVALID-INPUT)
    (asserts! (< start-time end-time) ERR-INVALID-INPUT)
    (asserts! (>= start-time (+ block-height (var-get min-advance-notice))) ERR-INVALID-INPUT)
    (asserts! (<= (- end-time start-time) (var-get max-event-duration)) ERR-INVALID-INPUT)
    (asserts! (> max-participants u0) ERR-INVALID-INPUT)
    (asserts! (<= registration-deadline start-time) ERR-INVALID-INPUT)

    (map-set events event-id {
      title: title,
      description: description,
      event-type: event-type,
      organizer: tx-sender,
      start-time: start-time,
      end-time: end-time,
      location: location,
      max-participants: max-participants,
      current-participants: u0,
      registration-deadline: registration-deadline,
      cost: cost,
      status: EVENT-STATUS-PLANNED,
      created-date: block-height,
      requirements: requirements,
      supplies-needed: supplies-needed,
      tags: tags
    })

    ;; Update organizer's engagement
    (update-engagement-score tx-sender u0 u1 u0)

    (var-set next-event-id (+ event-id u1))
    (ok event-id)))

(define-public (update-event-status (event-id uint) (new-status uint))
  (let ((event (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND)))
    (asserts! (or (is-contract-owner) (is-event-organizer event-id tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= new-status EVENT-STATUS-PLANNED) (<= new-status EVENT-STATUS-CANCELLED)) ERR-INVALID-INPUT)

    (map-set events event-id (merge event { status: new-status }))
    (ok true)))

;; Event participation
(define-public (register-for-event (event-id uint) (contribution (optional (string-ascii 200))) (dietary-restrictions (optional (string-ascii 200))) (special-needs (optional (string-ascii 200))))
  (let ((event (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND))
        (participant-key { event-id: event-id, participant: tx-sender }))
    (asserts! (is-active-resident tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status event) EVENT-STATUS-PLANNED) ERR-EVENT-CANCELLED)
    (asserts! (<= block-height (get registration-deadline event)) ERR-REGISTRATION-CLOSED)
    (asserts! (< (get current-participants event) (get max-participants event)) ERR-EVENT-FULL)
    (asserts! (is-none (map-get? event-participants participant-key)) ERR-ALREADY-REGISTERED)

    ;; Register participant
    (map-set event-participants participant-key {
      registration-date: block-height,
      participation-status: PARTICIPATION-STATUS-REGISTERED,
      contribution: contribution,
      dietary-restrictions: dietary-restrictions,
      special-needs: special-needs
    })

    ;; Update event participant count
    (map-set events event-id (merge event {
      current-participants: (+ (get current-participants event) u1)
    }))

    ;; Update participant's engagement
    (update-engagement-score tx-sender u0 u0 u1)

    (ok true)))

(define-public (cancel-registration (event-id uint))
  (let ((event (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND))
        (participant-key { event-id: event-id, participant: tx-sender })
        (participation (unwrap! (map-get? event-participants participant-key) ERR-NOT-REGISTERED)))
    (asserts! (is-eq (get participation-status participation) PARTICIPATION-STATUS-REGISTERED) ERR-INVALID-INPUT)
    (asserts! (> (get start-time event) block-height) ERR-EVENT-EXPIRED)

    ;; Update participation status
    (map-set event-participants participant-key (merge participation {
      participation-status: PARTICIPATION-STATUS-CANCELLED
    }))

    ;; Update event participant count
    (map-set events event-id (merge event {
      current-participants: (- (get current-participants event) u1)
    }))

    (ok true)))

(define-public (mark-attendance (event-id uint) (participant principal) (attended bool))
  (let ((event (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND))
        (participant-key { event-id: event-id, participant: participant })
        (participation (unwrap! (map-get? event-participants participant-key) ERR-NOT-REGISTERED)))
    (asserts! (or (is-contract-owner) (is-event-organizer event-id tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get participation-status participation) PARTICIPATION-STATUS-REGISTERED) ERR-INVALID-INPUT)
    (asserts! (>= block-height (get start-time event)) ERR-INVALID-INPUT)

    (if attended
      (begin
        (map-set event-participants participant-key (merge participation {
          participation-status: PARTICIPATION-STATUS-ATTENDED
        }))
        (update-engagement-score participant u1 u0 u0))
      (begin
        (map-set event-participants participant-key (merge participation {
          participation-status: PARTICIPATION-STATUS-NO-SHOW
        }))
        (update-no-show-count participant)))

    (ok true)))

;; Feedback and rating system
(define-public (submit-event-feedback (event-id uint) (rating uint) (feedback (string-ascii 500)) (suggestions (optional (string-ascii 300))) (would-attend-again bool))
  (let ((event (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND))
        (participant-key { event-id: event-id, participant: tx-sender })
        (participation (unwrap! (map-get? event-participants participant-key) ERR-NOT-REGISTERED))
        (feedback-key { event-id: event-id, participant: tx-sender }))
    (asserts! (is-eq (get participation-status participation) PARTICIPATION-STATUS-ATTENDED) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status event) EVENT-STATUS-COMPLETED) ERR-INVALID-INPUT)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-RATING)
    (asserts! (> (len feedback) u0) ERR-INVALID-INPUT)
    (asserts! (is-none (map-get? event-feedback feedback-key)) ERR-FEEDBACK-EXISTS)

    (map-set event-feedback feedback-key {
      rating: rating,
      feedback: feedback,
      suggestions: suggestions,
      would-attend-again: would-attend-again,
      feedback-date: block-height
    })

    (ok true)))

;; Resource contribution system
(define-public (pledge-resource (event-id uint) (resource-type (string-ascii 50)) (quantity uint))
  (let ((event (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND))
        (resource-key { event-id: event-id, resource-type: resource-type }))
    (asserts! (is-active-resident tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status event) EVENT-STATUS-PLANNED) ERR-EVENT-CANCELLED)
    (asserts! (> quantity u0) ERR-INVALID-INPUT)

    (match (map-get? event-resources resource-key)
      existing-resource
        (map-set event-resources resource-key (merge existing-resource {
          quantity-pledged: (+ (get quantity-pledged existing-resource) quantity),
          contributors: (unwrap-panic (as-max-len? (append (get contributors existing-resource) tx-sender) u20))
        }))
      (map-set event-resources resource-key {
        quantity-needed: quantity,
        quantity-pledged: quantity,
        contributors: (list tx-sender)
      }))

    ;; Update contributor's engagement
    (update-community-contributions tx-sender)

    (ok true)))

;; Recurring events
(define-public (create-recurring-event (base-event-id uint) (recurrence-pattern (string-ascii 50)) (end-recurrence (optional uint)))
  (let ((event (unwrap! (map-get? events base-event-id) ERR-EVENT-NOT-FOUND))
        (recurring-id (var-get next-recurring-id)))
    (asserts! (is-event-organizer base-event-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len recurrence-pattern) u0) ERR-INVALID-INPUT)

    (map-set recurring-events recurring-id {
      base-event-id: base-event-id,
      recurrence-pattern: recurrence-pattern,
      next-occurrence: (+ (get end-time event) u168), ;; Next week
      end-recurrence: end-recurrence,
      active: true
    })

    (var-set next-recurring-id (+ recurring-id u1))
    (ok recurring-id)))

;; Helper functions
(define-private (update-engagement-score (user principal) (attendance-delta uint) (organization-delta uint) (registration-delta uint))
  (match (map-get? community-engagement user)
    engagement
      (let ((new-attendance (+ (get total-events-attended engagement) attendance-delta))
            (new-organization (+ (get total-events-organized engagement) organization-delta))
            (new-registration (+ (get total-events-registered engagement) registration-delta))
            (new-score (+ (* new-attendance (var-get engagement-weight-attendance))
                         (* new-organization (var-get engagement-weight-organization)))))
        (map-set community-engagement user (merge engagement {
          total-events-attended: new-attendance,
          total-events-organized: new-organization,
          total-events-registered: new-registration,
          engagement-score: new-score,
          last-activity: block-height
        })))
    (map-set community-engagement user {
      total-events-organized: organization-delta,
      total-events-attended: attendance-delta,
      total-events-registered: registration-delta,
      no-show-count: u0,
      average-rating-given: u0,
      engagement-score: (+ (* attendance-delta (var-get engagement-weight-attendance))
                          (* organization-delta (var-get engagement-weight-organization))),
      last-activity: block-height,
      favorite-event-types: (list),
      community-contributions: u0
    })))

(define-private (update-no-show-count (user principal))
  (match (map-get? community-engagement user)
    engagement
      (map-set community-engagement user (merge engagement {
        no-show-count: (+ (get no-show-count engagement) u1)
      }))
    (map-set community-engagement user {
      total-events-organized: u0,
      total-events-attended: u0,
      total-events-registered: u0,
      no-show-count: u1,
      average-rating-given: u0,
      engagement-score: u0,
      last-activity: block-height,
      favorite-event-types: (list),
      community-contributions: u0
    })))

(define-private (update-community-contributions (user principal))
  (match (map-get? community-engagement user)
    engagement
      (map-set community-engagement user (merge engagement {
        community-contributions: (+ (get community-contributions engagement) u1)
      }))
    (map-set community-engagement user {
      total-events-organized: u0,
      total-events-attended: u0,
      total-events-registered: u0,
      no-show-count: u0,
      average-rating-given: u0,
      engagement-score: u0,
      last-activity: block-height,
      favorite-event-types: (list),
      community-contributions: u1
    })))

;; Administrative functions
(define-public (set-min-advance-notice (new-notice uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> new-notice u0) ERR-INVALID-INPUT)
    (var-set min-advance-notice new-notice)
    (ok true)))

(define-public (set-engagement-weights (attendance-weight uint) (organization-weight uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> attendance-weight u0) ERR-INVALID-INPUT)
    (asserts! (> organization-weight u0) ERR-INVALID-INPUT)
    (var-set engagement-weight-attendance attendance-weight)
    (var-set engagement-weight-organization organization-weight)
    (ok true)))

;; Read-only functions
(define-read-only (get-event (event-id uint))
  (map-get? events event-id))

(define-read-only (get-event-participation (event-id uint) (participant principal))
  (map-get? event-participants { event-id: event-id, participant: participant }))

(define-read-only (get-event-feedback (event-id uint) (participant principal))
  (map-get? event-feedback { event-id: event-id, participant: participant }))

(define-read-only (get-community-engagement (user principal))
  (map-get? community-engagement user))

(define-read-only (get-event-resources (event-id uint) (resource-type (string-ascii 50)))
  (map-get? event-resources { event-id: event-id, resource-type: resource-type }))

(define-read-only (get-recurring-event (recurring-id uint))
  (map-get? recurring-events recurring-id))

(define-read-only (get-next-event-id)
  (var-get next-event-id))

(define-read-only (is-user-registered (event-id uint) (user principal))
  (is-some (map-get? event-participants { event-id: event-id, participant: user })))
