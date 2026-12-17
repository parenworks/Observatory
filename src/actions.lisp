;;;; -*- encoding:utf-8 -*-
;;;; Fluxion Observatory - Action handlers
;;;;
;;;; Actions are triggered by data-on-click and data-on-change attributes.
;;;; Each one mutates state and returns nil (auto-patch) or a list of events.

(in-package #:observatory.actions)

;;; -------------------------------------------------------
;;; Helpers
;;; -------------------------------------------------------

(defun parse-int (str)
  "Safely parse an integer from STR. Returns NIL on failure."
  (when (and (stringp str) (<= 1 (length str) 9))
    (handler-case (parse-integer str)
      (error () nil))))

(defun refresh-panels (component &rest ids)
  "Return the affected panels immediately instead of waiting for a tick."
  (let ((session (fluxion.components:component-session component)))
    (loop for id in ids
          for panel = (fluxion.server:session-component session id)
          append (fluxion.components:patch-component panel :force t))))

;;; -------------------------------------------------------
;;; Service actions
;;; -------------------------------------------------------

(fluxion.components:defaction observatory.components:service-table :restart (c params)
  (let ((svc-name (cdr (assoc :service params))))
    (when svc-name
      (observatory.simulation:restart-service svc-name)))
  (refresh-panels c "service-table" "status-header" "activity-feed"))

;;; -------------------------------------------------------
;;; Capacity planner actions
;;; -------------------------------------------------------

(fluxion.components:defaction observatory.components:capacity-planner :set-rps (cp params)
  (let ((v (parse-int (cdr (assoc :value params)))))
    (when (and v (plusp v))
      (setf (fluxion.cells:cell-value
             (observatory.components:planner-rps-cell cp)) v)))
  nil)

(fluxion.components:defaction observatory.components:capacity-planner :set-workers (cp params)
  (let ((v (parse-int (cdr (assoc :value params)))))
    (when (and v (plusp v))
      (setf (fluxion.cells:cell-value
             (observatory.components:planner-workers-cell cp)) v)))
  nil)

(fluxion.components:defaction observatory.components:capacity-planner :set-target-cpu (cp params)
  (let ((v (parse-int (cdr (assoc :value params)))))
    (when (and v (> v 0) (<= v 100))
      (setf (fluxion.cells:cell-value
             (observatory.components:planner-target-cpu-cell cp)) v)))
  nil)

;;; -------------------------------------------------------
;;; Alert threshold actions
;;; -------------------------------------------------------

(defmacro def-threshold-action (action-name accessor &optional (maximum 100))
  `(fluxion.components:defaction observatory.components:alert-settings ,action-name (c params)
     (let ((v (parse-int (cdr (assoc :value params)))))
       (when (and v (<= 0 v ,maximum))
         (setf (,accessor (observatory.components:settings-thresholds c)) v)
         (observatory.simulation:add-activity
          (format nil "Threshold ~A changed to ~D"
                  ,(substitute #\Space #\- (string-downcase (subseq (symbol-name action-name) 4))) v))))
     (refresh-panels c "alert-settings" "status-header" "activity-feed")))

(def-threshold-action :set-cpu-warning
  observatory.simulation:alert-thresholds-cpu-warning)
(def-threshold-action :set-cpu-critical
  observatory.simulation:alert-thresholds-cpu-critical)
(def-threshold-action :set-queue-warning
  observatory.simulation:alert-thresholds-queue-warning 200)
(def-threshold-action :set-queue-critical
  observatory.simulation:alert-thresholds-queue-critical 200)
(def-threshold-action :set-latency-warning
  observatory.simulation:alert-thresholds-latency-warning 1000)
(def-threshold-action :set-latency-critical
  observatory.simulation:alert-thresholds-latency-critical 1000)

;;; -------------------------------------------------------
;;; Transaction demo action
;;; -------------------------------------------------------

(fluxion.components:defaction observatory.components:transaction-demo :deploy (c)
  (observatory.simulation:simulate-deployment)
  (refresh-panels c "status-header" "resource-cards" "service-table" "activity-feed"))
