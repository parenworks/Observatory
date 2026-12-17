;;;; -*- encoding:utf-8 -*-
;;;; Fluxion Observatory - Page rendering
;;;;
;;;; Assembles all components into the full dashboard page.

(in-package #:observatory.pages)

(defparameter *dashboard-css*
  (uiop:read-file-string (asdf:system-relative-pathname "observatory" "src/dashboard.css")))

(defun masthead ()
  (spinneret:with-html-string
    (:header
      (:nav :class "wrap" :aria-label "Dashboard"
        (:a :href "#overview" :class "brand"
          (:raw "<svg viewBox='0 0 40 40' aria-hidden='true' fill='none' stroke='currentColor' stroke-width='2'><circle cx='20' cy='20' r='13'/><ellipse cx='20' cy='20' rx='21' ry='7' transform='rotate(-38 20 20)'/><circle cx='20' cy='20' r='3' fill='currentColor'/></svg>")
          "Observatory")
        (:div :class "links"
          (:a :href "#overview" "Overview")
          (:a :href "#capacity-planner" "Capacity")
          (:a :href "#alert-settings" "Thresholds")
          (:a :href "#activity-feed" "Activity"))
        (:span :class "simulation" "Simulation")))))

(defun render-dashboard-page (&key status-header service-table resource-cards
                                   capacity-planner alert-settings activity-feed
                                   transaction-demo csrf-token)
  "Render the full Observatory dashboard page."
  (fluxion.render:render-page
   :title "Fluxion Observatory"
   :csrf-token csrf-token
   :head-html (format nil "<meta name='color-scheme' content='dark'><style>~A</style>"
                      *dashboard-css*)
   :body-html
   (concatenate 'string
    "<div id='overview'>" (masthead)
    "<main class='wrap'><div class='title-row'><h1>System overview</h1>"
    (fluxion.components:render transaction-demo)
    "</div>"
    (fluxion.components:render status-header)
    "<div class='dashboard-row'>"
    (fluxion.components:render service-table)
    (fluxion.components:render resource-cards)
    "</div><div class='dashboard-row'>"
    (fluxion.components:render capacity-planner)
    (fluxion.components:render alert-settings)
    "</div>" (fluxion.components:render activity-feed)
    "<footer>Fluxion Observatory <span>Common Lisp / Lattice / SSE</span></footer></main></div>")))
