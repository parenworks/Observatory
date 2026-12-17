;;;; -*- encoding:utf-8 -*-
;;;; Fluxion Observatory - CLOS components
;;;;
;;;; Each dashboard panel is a Fluxion component (CLOS class + render method).
;;;; Components read from the global simulation world and render to HTML.
;;;; The framework handles patching, morphing, and SSE transport.

(in-package #:observatory.components)

;;; -------------------------------------------------------
;;; Helpers
;;; -------------------------------------------------------

(defun status-class (status)
  "Return a CSS class for a status keyword."
  (case status
    (:healthy    "status-healthy")
    (:degraded   "status-degraded")
    (:warning    "status-warning")
    (:critical   "status-critical")
    (:down       "status-down")
    (:restarting "status-restarting")
    (t           "status-unknown")))

(defun status-label (status)
  "Return a human label for a status keyword."
  (case status
    (:healthy    "Healthy")
    (:degraded   "Degraded")
    (:warning    "Warning")
    (:critical   "Critical")
    (:down       "Down")
    (:restarting "Restarting…")
    (t           "Unknown")))

(defun progress-bar (label value max-val &key unit (warning 70) (critical 90))
  "Render an HTML progress bar string."
  (let* ((pct (if (zerop max-val) 0 (min 100 (round (* 100 value) max-val))))
         (bar-class (cond ((>= pct critical) "bar-critical")
                          ((>= pct warning)  "bar-warning")
                          (t                 "bar-healthy"))))
    (spinneret:with-html-string
      (:div :class "metric-card"
        (:div :class "metric-header"
          (:span :class "metric-label" label)
          (:span :class "metric-value"
                 (if unit
                     (format nil "~A~A" value unit)
                     (format nil "~A" value))))
        (:div :class "metric-bar"
          (:div :class (format nil "metric-fill ~A" bar-class)
                :style (format nil "width:~D%" pct)))))))

;;; -------------------------------------------------------
;;; 1. Status Header
;;; -------------------------------------------------------

(defclass status-header (fluxion.components:component)
  ((show-alerts :initform nil :accessor show-alerts)
   (thresholds :initarg :thresholds :accessor header-thresholds
               :initform (observatory.simulation:make-default-thresholds)))
  (:default-initargs :id "status-header"))

(defun traffic-plot (samples ceiling)
  "Render one minute of equally spaced two-second samples."
  (let ((points (loop for rate in (reverse samples) for i from 0
                      collect (* 20 i) collect (- 120 (round (* 120 rate) ceiling)))))
    (format nil "<svg class='plot' viewBox='0 0 600 120' preserveAspectRatio='none' role='img' aria-label='Simulated requests per second over the last minute'>
<defs><linearGradient id='wash' x2='0' y2='1'><stop stop-color='#49bdff' stop-opacity='.34'/><stop offset='1' stop-color='#49bdff' stop-opacity='.01'/></linearGradient></defs>
<path d='M0 0H600 M0 40H600 M0 80H600 M0 120H600' stroke='currentColor' stroke-dasharray='3 4' fill='none'/>
<polygon points='0,120 ~{~D,~D ~}600,120' fill='url(#wash)'/>
<polyline points='~{~D,~D ~}' fill='none' stroke='#53c4ff' stroke-width='2.4' stroke-linejoin='round' vector-effect='non-scaling-stroke'/></svg>"
            points points)))

(defmethod fluxion.components:render ((c status-header))
  (let* ((w observatory.simulation:*world*)
         (health (observatory.simulation:compute-health-score w))
         (overall (observatory.simulation:compute-overall-status w))
         (alerts (observatory.simulation:compute-active-alerts (header-thresholds c) w))
         (samples (observatory.simulation:world-traffic w))
         (peak (reduce #'max samples))
         (scale (* 60 (ceiling peak 60)))
         (time-str (observatory.simulation:format-time-now)))
    (spinneret:with-html-string
      (:div :id (fluxion.components:component-id c) :class "dashboard-row"
        (:section :class "panel traffic"
          (:div :class "panel-head" (:h2 "Request traffic")
            (:span :class "stamp" (format nil "Updated ~A" time-str)))
          (:div :class "rate" (observatory.simulation:world-request-rate w)
            (:small "req/s")
            (:span :class "peak" (format nil "Peak  ~D req/s" peak)))
          (:div :class "chart"
            (:div :class "scale" (dotimes (i 4) (:span (* (- 3 i) (/ scale 3)))))
            (:raw (traffic-plot samples scale))
            (:div :class "axis"
              (dolist (tick '("60s" "50s" "40s" "30s" "20s" "10s" "Now")) (:span tick)))))
        (:section :class "panel summary"
          (:div :class "panel-head" (:h2 "System health")
            (:span :class (format nil "status-dot ~A" (status-class overall))
                   (status-label overall)))
          (:div :class "health-body"
            (:div :class "ring" :style (format nil "--score:~D%;--tone:var(--~A)" health
                                               (cond ((>= health 80) "green")
                                                     ((>= health 50) "gold") (t "red")))
              (:strong (format nil "~D%" health)))
            (:div :class "health-info"
              (let ((services (observatory.simulation:world-services w)))
                (dolist (state '(:healthy :degraded :down :restarting))
                  (let ((n (count state services :key #'observatory.simulation:service-status)))
                    (when (or (plusp n) (not (eq state :restarting)))
                      (:div :class (status-class state) (:span (status-label state)) (:b n))))))))
          (:div :class "alerts"
            (:button :data-on-click "/action/status-header/toggle-alerts"
                     :aria-expanded (if (show-alerts c) "true" "false")
              (format nil "~D active alert~:P" (length alerts)))
            (when (show-alerts c)
              (if alerts (dolist (alert alerts) (:p alert)) (:p "All clear.")))))))))

(fluxion.components:defaction status-header :toggle-alerts (c)
  (setf (show-alerts c) (not (show-alerts c)))
  nil)

(defun service-icon (name)
  (let ((path (cond ((equal name "api-gateway") "M8 5l-6 7 6 7 M16 5l6 7-6 7 M14 3l-4 18")
                    ((equal name "database") "M4 6a8 3 0 1 0 16 0a8 3 0 1 0-16 0v12c0 4 16 4 16 0V6 M4 12c0 4 16 4 16 0")
                    ((equal name "worker-pool") "M12 3L2 8l10 5 10-5Z M2 12l10 5 10-5 M2 16l10 5 10-5")
                    ((equal name "sse-broker") "M3 12h4l3-8 4 16 3-8h4")
                    (t "M5 3h10l4 4v14H5Z M9 16v-3 M12 16V8 M15 16v-5"))))
    (format nil "<svg viewBox='0 0 24 24' fill='none' stroke='currentColor' stroke-width='1.6' stroke-linecap='round' stroke-linejoin='round' aria-hidden='true'><path d='~A'/></svg>" path)))

;;; -------------------------------------------------------
;;; 2. Service Monitor Table
;;; -------------------------------------------------------

(defclass service-table (fluxion.components:component)
  ()
  (:default-initargs :id "service-table"))

(defmethod fluxion.components:render ((c service-table))
  (let ((services (observatory.simulation:world-services observatory.simulation:*world*)))
    (spinneret:with-html-string
      (:div :id (fluxion.components:component-id c) :class "panel"
        (:div :class "panel-head" (:h2 "Service monitor")
          (:span :class "stamp" (format nil "~D services" (length services))))
        (:table :class "service-table"
          (:thead
            (:tr
              (:th "Service") (:th "Status") (:th "Latency") (:th "Errors") (:th "Action")))
          (:tbody
            (dolist (svc services)
              (:tr
                (:td :class "svc-name"
                  (:raw (service-icon (observatory.simulation:service-name svc)))
                  (observatory.simulation:service-display-name svc))
                (:td (:span :class (format nil "status-dot ~A"
                                           (status-class (observatory.simulation:service-status svc)))
                            (status-label (observatory.simulation:service-status svc))))
                (:td (if (eq (observatory.simulation:service-status svc) :down)
                         (:span :class "text-muted" "—")
                         (format nil "~Dms" (observatory.simulation:service-latency svc))))
                (:td (if (eq (observatory.simulation:service-status svc) :down)
                         (:span :class "text-muted" "—")
                         (format nil "~,1F%" (observatory.simulation:service-error-rate svc))))
                (:td
                  (case (observatory.simulation:service-status svc)
                    (:restarting
                     (:button :class "btn btn-disabled" :disabled t "Restarting…"))
                    (:down
                     (:button :class "btn btn-action"
                              :data-on-click "/action/service-table/restart"
                              :data-param-service (observatory.simulation:service-name svc)
                              "Start"))
                    (t
                     (:button :class "btn btn-action"
                              :data-on-click "/action/service-table/restart"
                              :data-param-service (observatory.simulation:service-name svc)
                              "Restart"))))))))))))

;;; -------------------------------------------------------
;;; 3. Resource Metric Cards
;;; -------------------------------------------------------

(defclass resource-cards (fluxion.components:component)
  ()
  (:default-initargs :id "resource-cards"))

(defmethod fluxion.components:render ((c resource-cards))
  (let ((w observatory.simulation:*world*))
    (spinneret:with-html-string
      (:div :id (fluxion.components:component-id c) :class "panel"
        (:h2 "Resource usage")
        (:div :class "metric-grid"
          (:raw (progress-bar "CPU Load"
                              (observatory.simulation:world-cpu w) 100
                              :unit "%"))
          (:raw (progress-bar "Memory"
                              (observatory.simulation:world-memory w) 100
                              :unit "%"))
          (:raw (progress-bar "Queue Depth"
                              (observatory.simulation:world-queue-depth w) 200
                              :unit " jobs" :warning 25 :critical 50))
          (:raw (progress-bar "Request Rate"
                              (observatory.simulation:world-request-rate w) 500
                              :unit "/s" :warning 60 :critical 80))
          (:raw (progress-bar "SSE Connections"
                              (observatory.simulation:world-sse-connections w) 50
                              :unit "" :warning 70 :critical 90)))))))

;;; -------------------------------------------------------
;;; 4. Capacity Planner (bidirectional propagators)
;;; -------------------------------------------------------

(defclass capacity-planner (fluxion.components:component)
  ((rps-cell         :accessor planner-rps-cell)
   (workers-cell     :accessor planner-workers-cell)
   (per-worker-cell  :accessor planner-per-worker-cell)
   (target-cpu-cell  :accessor planner-target-cpu-cell)
   (rec-workers-cell :accessor planner-rec-workers-cell)
   (delay-cell       :accessor planner-delay-cell)
   ;; Propagator refs (kept to avoid GC)
   (prop-forward     :accessor planner-prop-forward)
   (prop-reverse     :accessor planner-prop-reverse)
   (prop-recommend   :accessor planner-prop-recommend)
   (prop-delay       :accessor planner-prop-delay))
  (:default-initargs :id "capacity-planner"))

(defmethod initialize-instance :after ((cp capacity-planner) &key)
  ;; Base cells (user-editable)
  (let ((rps     (fluxion.cells:make-cell 1200 :name "rps"))
        (workers (fluxion.cells:make-cell 12   :name "workers"))
        (target  (fluxion.cells:make-cell 70   :name "target-cpu")))
    (setf (planner-rps-cell cp) rps
          (planner-workers-cell cp) workers
          (planner-target-cpu-cell cp) target)
    ;; Computed: requests per worker = rps / workers
    (setf (planner-per-worker-cell cp)
          (fluxion.cells:make-computed
           (lambda ()
             (let ((w (fluxion.cells:cell-value workers)))
               (if (zerop w) 0
                   (round (fluxion.cells:cell-value rps) w))))
           :name "per-worker"))
    ;; Computed: recommended workers = ceil(rps / (100 * target / 100))
    ;; i.e. how many workers to keep each at target% utilisation
    (setf (planner-rec-workers-cell cp)
          (fluxion.cells:make-computed
           (lambda ()
             (let ((t-cpu (fluxion.cells:cell-value target))
                   (r (fluxion.cells:cell-value rps)))
               (if (zerop t-cpu) 0
                   (ceiling r (max 1 (round (* 100 (/ t-cpu 100))))))))
           :name "rec-workers"))
    ;; Computed: estimated queue delay = f(rps, workers)
    (setf (planner-delay-cell cp)
          (fluxion.cells:make-computed
           (lambda ()
             (let* ((r (fluxion.cells:cell-value rps))
                    (w (max 1 (fluxion.cells:cell-value workers)))
                    (load-factor (/ r (* w 100.0))))
               (if (<= load-factor 1.0)
                   (round (* 10 load-factor))
                   (round (* 10 load-factor load-factor)))))
           :name "est-delay"))))

(defmethod fluxion.components:render ((cp capacity-planner))
  (let ((rps     (fluxion.cells:cell-value (planner-rps-cell cp)))
        (workers (fluxion.cells:cell-value (planner-workers-cell cp)))
        (per-w   (fluxion.cells:cell-value (planner-per-worker-cell cp)))
        (target  (fluxion.cells:cell-value (planner-target-cpu-cell cp)))
        (rec-w   (fluxion.cells:cell-value (planner-rec-workers-cell cp)))
        (delay   (fluxion.cells:cell-value (planner-delay-cell cp))))
    (spinneret:with-html-string
      (:div :id (fluxion.components:component-id cp) :class "panel"
        (:h2 "Capacity planner")
        (:p :class "panel-subtitle" "Model a workload without changing the simulation.")
        (:div :class "planner-grid"
          (:div :class "planner-field"
            (:label :for "rps" "Incoming req/s")
            (:input :id "rps" :min 1 :type "number" :data-debounce "180" :value (format nil "~D" rps)
                    :data-on-input "/action/capacity-planner/set-rps"
                    :class "planner-input"))
          (:div :class "planner-field"
            (:label :for "workers" "Workers")
            (:input :id "workers" :min 1 :type "number" :data-debounce "180" :value (format nil "~D" workers)
                    :data-on-input "/action/capacity-planner/set-workers"
                    :class "planner-input"))
          (:div :class "planner-field planner-derived"
            (:label "Req per worker")
            (:span :class "planner-value" (format nil "~D" per-w)))
          (:div :class "planner-field"
            (:label :for "target" "Target CPU %")
            (:input :id "target" :type "number" :data-debounce "180" :value (format nil "~D" target)
                    :data-on-input "/action/capacity-planner/set-target-cpu"
                    :class "planner-input"
                    :min "1" :max "100"))
          (:div :class "planner-field planner-derived"
            (:label "Recommended workers")
            (:span :class "planner-value" (format nil "~D" rec-w)))
          (:div :class "planner-field planner-derived"
            (:label "Est. queue delay")
            (:span :class "planner-value" (format nil "~Dms" delay))))))))

;;; -------------------------------------------------------
;;; 5. Alert Threshold Settings
;;; -------------------------------------------------------

(defclass alert-settings (fluxion.components:component)
  ((thresholds :initarg :thresholds :accessor settings-thresholds
               :initform (observatory.simulation:make-default-thresholds)))
  (:default-initargs :id "alert-settings"))

(defun threshold-field (label value action &key (min-val 0) (max-val 100) unit)
  "Render a single threshold input."
  (spinneret:with-html-string
    (:div :class "threshold-field"
      (:label :for (subseq action (1+ (position #\/ action :from-end t)))
        (if unit (format nil "~A (~A)" label unit) label))
      (:input :type "number" :id (subseq action (1+ (position #\/ action :from-end t)))
              :value (format nil "~D" value)
              :data-on-change action
              :class "threshold-input"
              :min (format nil "~D" min-val)
              :max (format nil "~D" max-val)))))

(defmethod fluxion.components:render ((c alert-settings))
  (let ((th (settings-thresholds c)))
    (spinneret:with-html-string
      (:div :id (fluxion.components:component-id c) :class "panel"
        (:h2 "Alert thresholds")
        (:p :class "panel-subtitle" "Changes take effect immediately")
        (:div :class "threshold-grid"
          (:raw (threshold-field "CPU warning"
                  (observatory.simulation:alert-thresholds-cpu-warning th)
                  "/action/alert-settings/set-cpu-warning" :unit "%"))
          (:raw (threshold-field "CPU critical"
                  (observatory.simulation:alert-thresholds-cpu-critical th)
                  "/action/alert-settings/set-cpu-critical" :unit "%"))
          (:raw (threshold-field "Queue warning"
                  (observatory.simulation:alert-thresholds-queue-warning th)
                  "/action/alert-settings/set-queue-warning" :max-val 200 :unit "jobs"))
          (:raw (threshold-field "Queue critical"
                  (observatory.simulation:alert-thresholds-queue-critical th)
                  "/action/alert-settings/set-queue-critical" :max-val 200 :unit "jobs"))
          (:raw (threshold-field "Latency warning"
                  (observatory.simulation:alert-thresholds-latency-warning th)
                  "/action/alert-settings/set-latency-warning" :max-val 1000 :unit "ms"))
          (:raw (threshold-field "Latency critical"
                  (observatory.simulation:alert-thresholds-latency-critical th)
                  "/action/alert-settings/set-latency-critical" :max-val 1000 :unit "ms")))
        (:div :id "threshold-errors")))))

;;; -------------------------------------------------------
;;; 6. Activity Feed
;;; -------------------------------------------------------

(defclass activity-feed (fluxion.components:component)
  ()
  (:default-initargs :id "activity-feed"))

(defmethod fluxion.components:render ((c activity-feed))
  (let ((log (observatory.simulation:world-activity-log observatory.simulation:*world*)))
    (spinneret:with-html-string
      (:div :id (fluxion.components:component-id c) :class "panel"
        (:h2 "Activity feed")
        (:div :class "feed-list"
          (if log
              (dolist (entry (subseq log 0 (min 20 (length log))))
                (:div :class "feed-entry"
                  (:span :class "feed-time" (car entry))
                  (:span :class "feed-msg" (cdr entry))))
              (:p :class "text-muted" "No activity yet.")))))))

;;; -------------------------------------------------------
;;; 7. Transaction Demo
;;; -------------------------------------------------------

(defclass transaction-demo (fluxion.components:component)
  ()
  (:default-initargs :id "transaction-demo"))

(defmethod fluxion.components:render ((c transaction-demo))
  (spinneret:with-html-string
    (:div :id (fluxion.components:component-id c) :class "transaction-panel"
      (:button :class "btn btn-deploy" :data-disable-during-request t
               :data-on-click "/action/transaction-demo/deploy"
               (:raw "<svg viewBox='0 0 20 20' aria-hidden='true' fill='none' stroke='currentColor' stroke-width='1.7'><path d='M10 14V3M5 8l5-5 5 5M3 12v5h14v-5'/></svg>")
               "Simulate Deployment"))))
