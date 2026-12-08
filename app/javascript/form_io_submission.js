/***
 * Logic for handling submitting forms to Form.io
 * Shared by new and edit views
 *
 * form - Formio form object
 * surveyUrl - url of the form within Form.io (not NUCore)
 * surveyCompleteUrl - NUCore url to post to after data has been submitted to Form.io
 * prefillData - only be set for new form submissions (not editing)
***/

window.handleFormioSubmission = (form, surveyUrl, surveyCompleteUrl, prefillData) => {
  if (prefillData) {
    form.submission = { data: prefillData };
  }

  form.on('submitDone', function(submission) {
    if (prefillData) {
      // Prevent double-clicks from breaking things
      if (!surveyUrl.includes(submission._id)) {
        surveyUrl = surveyUrl + submission._id;
      }
    }
    var orderDetailData = {
      order_detail: submission.data,
      survey_url: surveyUrl,
      survey_edit_url: surveyUrl
    }

    jQuery.ajax({
      type: "post",
      data: orderDetailData,
      url:  surveyCompleteUrl,
      timeout: 25000
    });
  });
};

/***
 * Saves edits through NUCore, which updates the submission in Form.io
 * using the server-side API key
 *
 * form - Formio form object
 * updateUrl - NUCore url that updates the submission in Form.io
 * errorMessage - message shown when the update fails
***/

window.handleFormioAuthenticatedUpdate = (form, updateUrl, errorMessage) => {
  form.nosubmit = true;

  form.on('submit', function(submission, saved) {
    if (saved) {
      return;
    }

    jQuery.ajax({
      type: "put",
      url: updateUrl,
      contentType: "application/json",
      dataType: "json",
      data: JSON.stringify({ submission: { data: submission.data } }),
      timeout: 25000
    }).done(function(updatedSubmission) {
      form.emit('submitDone', updatedSubmission);
    }).fail(function() {
      form.setAlert('danger', errorMessage);
    });
  });
};
