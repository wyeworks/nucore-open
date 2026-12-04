$(document).ready(function() {
  initDatepickers();

  function reservationInput(fieldName) {
    return $(`[name="reservation[${fieldName}]"]`);
  }

  let isDailyBooking = reservationInput('duration_days').length > 0;

  // initialize datepicker
  function initDatepickers() {
    $('input[type="date"]').change(function() {
      var parts = $(this).val().split('-');
      if (parts.length !== 3) return;
      var d = new Date(parts[0], parts[1] - 1, parts[2]);
      $('#calendar').fullCalendar('gotoDate', d);
    });
  }

  /* Copy in actual times from reservation time */
  function copyReservationTimeIntoActual(e) {
    e.preventDefault()
    $(this).fadeOut('fast');
    // copy each reserve_xxx field to actual_xxx
    $('[name^="reservation[reserve_"]').each(function() {
      var actual_name = this.name.replace(/reserve_(.*)$/, "actual_$1");
      $("[name='" + actual_name + "']").val($(this).val());
    });

    // duration_mins doesn't follow the same pattern, so do it separately
    var newval = reservationInput('duration_mins').val();

    $('[name="reservation[actual_duration_mins]_display"]').val(newval).trigger('change');
  }

  $('.copy_actual_from_reservation a').click(copyReservationTimeIntoActual);

  /*
   * The reservation window depends on the account being charged, so narrow
   * the date pickers and calendar to the selected account's last date.
   * With no account selected, allow the latest date of any account.
   */
  function updateMaxDateForAccount() {
    const accountSelect = $(".js--reservationAccount");
    const maxDates = accountSelect.data("max-dates");
    if (!maxDates) return;

    const allDates = Object.values(maxDates).sort();
    const maxDate = maxDates[accountSelect.val()] || allDates[allDates.length - 1];
    if (!maxDate) return;

    $('[name="reservation[reserve_start_date]"], [name="reservation[reserve_end_date]"]').attr("max", maxDate);
    window.maxDate = maxDate.replace(/-/g, "");
  }

  $(".js--reservationAccount").change(updateMaxDateForAccount);
  updateMaxDateForAccount();

  const reservationFormEl = $(".js--reservationForm");
  const formHandlerOpts = {
    "start": [
      "reservation[reserve_start_date]",
      "reservation[reserve_start_hour]",
      "reservation[reserve_start_min]",
      "reservation[reserve_start_meridian]"
    ],
    "end": [
      "reservation[reserve_end_date]",
      "reservation[reserve_end_hour]",
      "reservation[reserve_end_min]",
      "reservation[reserve_end_meridian]"
    ],
  };

  if (isDailyBooking) {
    new DailyReservationTimeFieldAdjustor(
      reservationFormEl,
      {
        ...formHandlerOpts,
        "duration": "reservation[duration_days]"
      }
    );
  } else if (typeof reserveInterval !== 'undefined') {
    new ReservationTimeFieldAdjustor(
      reservationFormEl,
      {
        ...formHandlerOpts,
        "duration": "reservation[duration_mins]"
      },
      reserveInterval,
    );
  }
  new ReservationCalendar().init($("#calendar"), reservationFormEl, isDailyBooking);
});

